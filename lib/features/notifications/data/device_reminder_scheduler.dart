import 'dart:convert';

import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/notifications/data/local_notification_port.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';

class ScheduledDeviceReminder {
  const ScheduledDeviceReminder({
    required this.id,
    required this.occurrenceId,
    required this.title,
    required this.body,
    required this.when,
    required this.payload,
    required this.immediate,
  });

  final int id;
  final String occurrenceId;
  final String title;
  final String body;
  final DateTime when;
  final String payload;

  /// True when [when] is already in the past, so the OS must not be asked to
  /// schedule it. The scheduler posts one immediate alert instead.
  final bool immediate;
}

String scheduledReminderKey(String occurrenceId) => 'scheduled:$occurrenceId';

String shownReminderKey(String occurrenceId) => 'shown:$occurrenceId';

/// Keeps the operating system's scheduled reminders aligned with the books.
class DeviceReminderScheduler {
  DeviceReminderScheduler({
    required this.store,
    required this.port,
    this.leadTime = const Duration(days: 1),
    this.reminderHour = 9,
  });

  final MockHouseholdStore store;
  final LocalNotificationPort port;

  /// How long before the due date the device reminder fires.
  final Duration leadTime;

  /// Local hour used for the day-before reminder.
  final int reminderHour;

  final Map<int, String> _armed = {};

  Future<void> syncAll() async {
    await port.initialize();
    var permission = await port.permissionStatus();
    if (!store.deviceNotificationAsked) {
      permission = await port.requestPermission();
      store.deviceNotificationAsked = true;
      await store.persist();
    }
    final pending = await port.pendingIds();
    if (permission != DeviceNotificationPermission.granted) {
      for (final id in pending) {
        await port.cancel(id);
      }
      _armed.clear();
      return;
    }
    final desired = planDeviceReminders(
      store,
      leadTime: leadTime,
      reminderHour: reminderHour,
    );
    final future = [
      for (final item in desired)
        if (!item.immediate &&
            !store.deliveredDeviceReminders.contains(
              shownReminderKey(item.occurrenceId),
            ))
          item,
    ];
    final wanted = {for (final item in future) item.id};
    for (final id in pending) {
      if (wanted.contains(id)) continue;
      await port.cancel(id);
      _armed.remove(id);
    }
    var remember = false;
    for (final item in future) {
      final signature = '${item.when.toIso8601String()}|${item.payload}';
      final known = _armed[item.id] == signature && pending.contains(item.id);
      if (!known) {
        await port.schedule(
          id: item.id,
          title: item.title,
          body: item.body,
          when: item.when,
          payload: item.payload,
        );
        _armed[item.id] = signature;
      }
      remember = store.deliveredDeviceReminders.add(
            scheduledReminderKey(item.occurrenceId),
          ) ||
          remember;
    }
    for (final item in desired) {
      if (!item.immediate) continue;
      final shown = shownReminderKey(item.occurrenceId);
      if (store.deliveredDeviceReminders.contains(shown)) continue;
      final scheduled = scheduledReminderKey(item.occurrenceId);
      final handedToOs = store.deliveredDeviceReminders.contains(scheduled);
      final stillWaiting = pending.contains(item.id);
      if (handedToOs && !stillWaiting) continue;
      await port.show(AppNotification(
        id: '${item.occurrenceId}:dueSoon',
        kind: NotificationKind.recurringDueSoon,
        actorName: 'Reminder',
        subject: item.title,
        createdAt: store.today(),
        read: false,
        detail: item.body,
        sourceKey: item.payload,
      ));
      remember = store.deliveredDeviceReminders.add(shown) || remember;
    }
    if (remember) await store.persist();
  }
}

List<ScheduledDeviceReminder> planDeviceReminders(
  MockHouseholdStore store, {
  Duration leadTime = const Duration(days: 1),
  int reminderHour = 9,
}) {
  final now = store.today();
  final today = dateOnly(now);
  final plans = <ScheduledDeviceReminder>[];
  final households = [store.household, ...store.extraHouseholds.values];
  for (final profile in households) {
    final ledger = store.ledgerFor(profile.id);
    final templates = {for (final item in ledger.templates) item.id: item};
    if (!_anyoneAllows(store, profile.id, ledger, NotificationKind.recurringDueSoon)) {
      continue;
    }
    for (final occurrence in ledger.recurringOccurrences) {
      if (!_eligible(occurrence, profile.id, templates)) continue;
      final due = dateOnly(occurrence.dueDate);
      if (due.isBefore(today)) continue;
      final when = _reminderInstant(
        due: due,
        now: now,
        leadTime: leadTime,
        reminderHour: reminderHour,
      );
      plans.add(ScheduledDeviceReminder(
        id: stableNotificationId('${occurrence.id}:dueSoon'),
        occurrenceId: occurrence.id,
        title: 'Due soon',
        body: '${occurrence.name} is due on ${_dayStamp(due)}.',
        when: when,
        payload: jsonEncode({
          'householdId': profile.id,
          'templateId': occurrence.templateId,
          'occurrenceId': occurrence.id,
          'kind': NotificationKind.recurringDueSoon.name,
        }),
        immediate: !when.isAfter(now),
      ));
    }
  }
  return plans;
}

/// 09:00 on the calendar day before the due date, in the same zone as [now].
DateTime _reminderInstant({
  required DateTime due,
  required DateTime now,
  required Duration leadTime,
  required int reminderHour,
}) {
  final leadDays = leadTime.isNegative ? 0 : leadTime.inDays;
  final fireDay = DateTime(due.year, due.month, due.day - leadDays);
  final hour = reminderHour.clamp(0, 23);
  if (now.isUtc) {
    return DateTime.utc(fireDay.year, fireDay.month, fireDay.day, hour);
  }
  return DateTime(fireDay.year, fireDay.month, fireDay.day, hour);
}

bool _eligible(
  RecurringOccurrence occurrence,
  String householdId,
  Map<String, RecurringExpenseTemplate> templates,
) {
  if (occurrence.householdId != householdId) return false;
  if (occurrence.isPaid || occurrence.isCancelled || occurrence.needsReview) {
    return false;
  }
  final template = templates[occurrence.templateId];
  if (template == null || template.archived || !template.active) return false;
  return true;
}

/// Shared-phone rule: one tray alarm if any member who can see reminders
/// still allows this kind. The signed-in member is not consulted, because the
/// alarm has to be registered while the app is closed. In-app rows stay
/// per member.
bool _anyoneAllows(
  MockHouseholdStore store,
  String householdId,
  HouseholdLedger ledger,
  NotificationKind kind,
) {
  final members = [
    for (final member in store.members)
      if (member.householdId == householdId && _canSeeReminders(member)) member,
  ];
  if (members.isEmpty) return false;
  for (final member in members) {
    NotificationPreference? saved;
    for (final item in ledger.notificationPreferences) {
      if (item.memberId == member.id && item.householdId == householdId) {
        saved = item;
        break;
      }
    }
    final preference = saved ??
        NotificationPreference(householdId: householdId, memberId: member.id);
    if (preference.allows(kind)) return true;
  }
  return false;
}

bool _canSeeReminders(HouseholdMember member) {
  return member.permissions.canManageExpenses ||
      member.permissions.canViewSalaryPlan;
}

String _dayStamp(DateTime day) {
  final month = day.month.toString().padLeft(2, '0');
  final date = day.day.toString().padLeft(2, '0');
  return '${day.year}-$month-$date';
}
