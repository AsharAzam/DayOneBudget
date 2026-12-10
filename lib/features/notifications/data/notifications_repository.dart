import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/network/api_client.dart';
import 'package:day_one_budget/core/network/api_endpoints.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/notifications/data/local_notification_port.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';

abstract class NotificationsRepository {
  Future<List<AppNotification>> list();
  Future<void> markAllRead();
  Future<void> markRead(String id);
  Future<NotificationPreference> preference();
  Future<void> savePreference(NotificationPreference preference);
  Future<int> refreshRecurringReminders({String? householdId});
}

class MockNotificationsRepository implements NotificationsRepository {
  MockNotificationsRepository(
    this._store, {
    LocalNotificationPort? localNotifications,
    this.onPreferenceSaved,
  }) : _local = localNotifications ?? const NoopLocalNotificationPort();

  final Future<void> Function()? onPreferenceSaved;

  /// Unpaid dues from today through this many days ahead become due-soon rows.
  static const dueSoonDays = 3;

  final MockHouseholdStore _store;
  final LocalNotificationPort _local;

  HouseholdLedger get _book => _store.activeLedger;

  @override
  Future<List<AppNotification>> list() async {
    final viewer = _viewer;
    final preference = viewer == null ? null : _storedPreference(viewer);
    final copy = [
      for (final item in _book.notifications)
        if (_visible(item, viewer, preference)) item,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return copy;
  }

  @override
  Future<void> markAllRead() async {
    final viewer = _viewer;
    final preference = viewer == null ? null : _storedPreference(viewer);
    var changed = false;
    final items = _book.notifications;
    for (var index = 0; index < items.length; index++) {
      final item = items[index];
      if (item.read || !_visible(item, viewer, preference)) continue;
      items[index] = item.copyWith(read: true);
      changed = true;
    }
    if (changed) await _store.persist();
  }

  @override
  Future<void> markRead(String id) async {
    final viewer = _viewer;
    final preference = viewer == null ? null : _storedPreference(viewer);
    final items = _book.notifications;
    final index = items.indexWhere((item) => item.id == id);
    if (index < 0 || !_visible(items[index], viewer, preference)) {
      throw const PermissionDeniedException(
        'That notification is not in this household.',
      );
    }
    if (items[index].read) return;
    items[index] = items[index].copyWith(read: true);
    await _store.persist();
  }

  @override
  Future<NotificationPreference> preference() async {
    final viewer = _requireViewer();
    return _storedPreference(viewer);
  }

  @override
  Future<void> savePreference(NotificationPreference preference) async {
    final viewer = _requireViewer();
    if (preference.memberId != viewer.id ||
        preference.householdId != viewer.householdId) {
      throw const PermissionDeniedException(
        'You can change only your own notification preferences.',
      );
    }
    final ledger = _store.ledgerFor(viewer.householdId);
    final index = ledger.notificationPreferences.indexWhere(
      (item) => item.memberId == viewer.id,
    );
    if (index < 0) {
      ledger.notificationPreferences.add(preference);
    } else {
      ledger.notificationPreferences[index] = preference;
    }
    await _store.persist();
    final hook = onPreferenceSaved;
    if (hook != null) await hook();
  }

  /// Creates missing due-soon and overdue rows for one restored household.
  ///
  /// Existing rows, paid occurrences, and other households stay as they are.
  /// Returns how many rows were added.
  @override
  Future<int> refreshRecurringReminders({String? householdId}) async {
    final profile = _restoredHousehold(householdId ?? _store.activeProfile.id);
    final ledger = _store.ledgerFor(profile.id);
    final before = [...ledger.notifications];
    final created = _collectReminders(profile.id, ledger);
    if (created.isEmpty) return 0;
    try {
      await _store.persist();
    } catch (_) {
      ledger.notifications
        ..clear()
        ..addAll(before);
      rethrow;
    }
    for (final item in created) {
      if (item.kind == NotificationKind.recurringOverdue) {
        await _local.show(item);
      }
    }
    return created.length;
  }

  List<AppNotification> _collectReminders(
    String householdId,
    HouseholdLedger ledger,
  ) {
    final today = dateOnly(_store.today());
    final horizon = today.add(const Duration(days: dueSoonDays));
    final members = [
      for (final member in _store.members)
        if (member.householdId == householdId && _canSeeReminders(member))
          member,
    ];
    final created = <AppNotification>[];
    for (final occurrence in ledger.recurringOccurrences) {
      if (occurrence.householdId != householdId) continue;
      if (occurrence.isPaid ||
          occurrence.isCancelled ||
          occurrence.needsReview) {
        continue;
      }
      final due = dateOnly(occurrence.dueDate);
      final NotificationKind? kind;
      if (due.isBefore(today)) {
        kind = NotificationKind.recurringOverdue;
      } else if (!due.isAfter(horizon)) {
        kind = NotificationKind.recurringDueSoon;
      } else {
        kind = null;
      }
      if (kind == null) continue;
      for (final member in members) {
        final preference = _preferenceFor(ledger, householdId, member.id);
        if (!preference.allows(kind)) continue;
        final id = '$householdId:${member.id}:${occurrence.id}:${kind.name}';
        final notification = AppNotification(
          id: id,
          kind: kind,
          actorName: 'Reminder',
          subject: occurrence.name,
          createdAt: _store.today(),
          read: false,
          detail: _dayStamp(due),
          householdId: householdId,
          recipientMemberId: member.id,
          sourceKey: id,
        );
        if (_store.addNotification(notification)) created.add(notification);
      }
    }
    return created;
  }

  HouseholdMember? get _viewer {
    final id = _store.currentMemberId;
    if (id == null) return null;
    final member = _store.findMember(id);
    if (member == null) return null;
    if (member.householdId != _store.activeProfile.id) return null;
    return member;
  }

  HouseholdMember _requireViewer() {
    final viewer = _viewer;
    if (viewer == null) {
      throw const PermissionDeniedException(
        'Sign in before changing notifications.',
      );
    }
    return viewer;
  }

  NotificationPreference _storedPreference(HouseholdMember member) {
    return _preferenceFor(_book, member.householdId, member.id);
  }

  NotificationPreference _preferenceFor(
    HouseholdLedger ledger,
    String householdId,
    String memberId,
  ) {
    for (final item in ledger.notificationPreferences) {
      if (item.memberId == memberId && item.householdId == householdId) {
        return item;
      }
    }
    return NotificationPreference(
      householdId: householdId,
      memberId: memberId,
    );
  }

  bool _visible(
    AppNotification item,
    HouseholdMember? viewer,
    NotificationPreference? preference,
  ) {
    if (item.recipientMemberId != null &&
        item.recipientMemberId != viewer?.id) {
      return false;
    }
    if (viewer == null) return item.recipientMemberId == null;
    if (item.householdId.isNotEmpty &&
        item.householdId != viewer.householdId) {
      return false;
    }
    final choices = preference ??
        NotificationPreference(
          householdId: viewer.householdId,
          memberId: viewer.id,
        );
    if (!choices.allows(item.kind)) return false;
    if (item.isRecurringReminder) return _canSeeReminders(viewer);
    return viewer.permissions.canViewRequests ||
        viewer.permissions.canManageExpenses ||
        viewer.permissions.canViewSalaryPlan;
  }

  bool _canSeeReminders(HouseholdMember member) {
    return member.permissions.canManageExpenses ||
        member.permissions.canViewSalaryPlan;
  }

  HouseholdProfile _restoredHousehold(String householdId) {
    if (householdId == _store.household.id) return _store.household;
    final extra = _store.extraHouseholds[householdId];
    if (extra != null) return extra;
    throw const ValidationException('That household was not found.');
  }

  String _dayStamp(DateTime day) {
    final month = day.month.toString().padLeft(2, '0');
    final date = day.day.toString().padLeft(2, '0');
    return '${day.year}-$month-$date';
  }
}

class RemoteNotificationsRepository implements NotificationsRepository {
  RemoteNotificationsRepository(this._client, this._householdId);

  final ApiClient _client;
  final String _householdId;

  @override
  Future<List<AppNotification>> list() {
    return _client.get(
      ApiEndpoints.notifications(_householdId),
      (json) => (json as List<dynamic>)
          .map((item) => AppNotification.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  @override
  Future<void> markAllRead() {
    return _client
        .postVoid(ApiEndpoints.readNotifications(_householdId), const {});
  }

  @override
  Future<void> markRead(String id) async {}

  @override
  Future<NotificationPreference> preference() async {
    return NotificationPreference(
      householdId: _householdId,
      memberId: '',
    );
  }

  @override
  Future<void> savePreference(NotificationPreference preference) async {}

  @override
  Future<int> refreshRecurringReminders({String? householdId}) async => 0;
}
