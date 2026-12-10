import 'dart:convert';
import 'dart:io';

import 'package:day_one_budget/app/persistent_store.dart';
import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/household_database.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/notifications/data/local_notification_port.dart';
import 'package:day_one_budget/features/notifications/data/notifications_repository.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';
import 'package:day_one_budget/features/notifications/presentation/notifications_screen.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final today = DateTime(2026, 12, 8);

  MockHouseholdStore books() => MockHouseholdStore(clock: () => today);

  void addOccurrence(
    HouseholdLedger ledger, {
    required String id,
    required String householdId,
    required DateTime due,
    String name = 'Rent',
    String? paidExpenseId,
    bool needsReview = false,
    RecurringOccurrenceStatus status = RecurringOccurrenceStatus.scheduled,
  }) {
    ledger.recurringOccurrences.add(RecurringOccurrence(
      id: id,
      householdId: householdId,
      templateId: 'rent',
      name: name,
      amount: 80000,
      categoryName: 'rent',
      dueDate: due,
      paidExpenseId: paidExpenseId,
      needsReview: needsReview,
      status: status,
    ));
  }

  test('old notification records still load and reminders stay isolated', () async {
    final legacy = AppNotification.fromJson({
      'id': 'note-shoes',
      'kind': 'requestSubmitted',
      'actorName': 'Hira Qureshi',
      'subject': 'School shoes',
      'createdAt': '2026-12-08T00:00:00.000',
      'read': false,
    });
    expect(legacy.householdId, isEmpty);
    expect(legacy.recipientMemberId, isNull);
    expect(legacy.sourceKey, isNull);

    final store = books();
    store.currentMemberId = 'amina';
    addOccurrence(
      store.ledgerFor('household-demo'),
      id: 'household-demo:rent:2026-12-10',
      householdId: 'household-demo',
      due: DateTime(2026, 12, 10),
    );
    addOccurrence(
      store.ledgerFor('household-demo'),
      id: 'household-demo:rent:2026-12-01',
      householdId: 'household-demo',
      due: DateTime(2026, 12, 1),
      name: 'Old rent',
    );
    addOccurrence(
      store.ledgerFor('household-demo'),
      id: 'household-demo:rent:2026-12-06',
      householdId: 'household-demo',
      due: DateTime(2026, 12, 6),
      paidExpenseId: 'expense-rent',
    );
    addOccurrence(
      store.ledgerFor('household-demo'),
      id: 'household-demo:rent:2026-11-07',
      householdId: 'household-demo',
      due: DateTime(2026, 11, 7),
      needsReview: true,
      name: 'Not on record',
    );
    addOccurrence(
      store.ledgerFor('household-demo'),
      id: 'household-demo:rent:2026-12-09',
      householdId: 'household-demo',
      due: DateTime(2026, 12, 9),
      status: RecurringOccurrenceStatus.cancelled,
    );
    store.createHousehold(
      id: 'household-east',
      name: 'East House',
      country: 'Pakistan',
      currencyCode: 'PKR',
      founderId: 'east-noor',
      founderName: 'Noor',
    );
    store.members.add(const HouseholdMember(
      id: 'east-noor',
      name: 'Noor',
      role: AppRole.earner,
      permissions: FamilyPermissions.earnerAdmin,
      householdId: 'household-east',
    ));
    addOccurrence(
      store.ledgerFor('household-east'),
      id: 'household-east:rent:2026-12-01',
      householdId: 'household-east',
      due: DateTime(2026, 12, 1),
      name: 'East rent',
    );

    final shown = <String>[];
    final repo = MockNotificationsRepository(
      store,
      localNotifications: _RecordingPort(shown),
    );
    expect(await repo.refreshRecurringReminders(householdId: 'household-demo'), 4);
    expect(shown, hasLength(2));
    expect(shown.every((id) => id.contains('recurringOverdue')), isTrue);
    expect(await repo.refreshRecurringReminders(householdId: 'household-demo'), 0);
    expect(shown, hasLength(2));
    expect(
      store.ledgerFor('household-demo').notifications.where(
            (item) => item.id == 'note-shoes',
          ),
      isNotEmpty,
    );

    final amina = (await repo.list()).map((item) => item.subject).toList();
    expect(amina, contains('Rent'));
    expect(amina, contains('Old rent'));
    expect(amina, contains('School shoes'));
    expect(amina, isNot(contains('East rent')));
    expect(
      (await repo.list()).where((item) => item.recipientMemberId == 'omar'),
      isEmpty,
    );

    store.currentMemberId = 'omar';
    final omar = await repo.list();
    expect(omar.map((item) => item.subject), contains('Rent'));
    expect(
      omar.every((item) => item.recipientMemberId != 'amina'),
      isTrue,
    );

    store.currentMemberId = 'hira';
    final hira = await repo.list();
    expect(hira.map((item) => item.subject), contains('School shoes'));
    expect(hira.map((item) => item.subject), isNot(contains('Rent')));
    expect(hira.map((item) => item.subject), isNot(contains('Old rent')));

    store.currentMemberId = 'east-noor';
    expect(
      await repo.refreshRecurringReminders(householdId: 'household-east'),
      1,
    );
    expect((await repo.list()).map((item) => item.subject), ['East rent']);
    expect(
      store.ledgerFor('household-demo').notifications.map((item) => item.subject),
      isNot(contains('East rent')),
    );
    expect(
      store.ledgerFor('household-demo').recurringOccurrences.singleWhere(
            (item) => item.id == 'household-demo:rent:2026-12-06',
          ).paidExpenseId,
      'expense-rent',
    );
  });

  test('preferences hide a member reminders without deleting them', () async {
    final store = books();
    store.currentMemberId = 'amina';
    addOccurrence(
      store.ledgerFor('household-demo'),
      id: 'household-demo:rent:2026-12-10',
      householdId: 'household-demo',
      due: DateTime(2026, 12, 10),
    );
    final repo = MockNotificationsRepository(store);
    await repo.refreshRecurringReminders(householdId: 'household-demo');
    final before = store.ledgerFor('household-demo').notifications.length;
    await repo.savePreference(
      const NotificationPreference(
        householdId: 'household-demo',
        memberId: 'amina',
        dueSoon: false,
      ),
    );
    expect((await repo.list()).map((item) => item.kind),
        isNot(contains(NotificationKind.recurringDueSoon)));
    expect(store.ledgerFor('household-demo').notifications, hasLength(before));
    expect(
      store.findMember('amina')!.permissions.canManageExpenses,
      isTrue,
    );

    store.currentMemberId = 'omar';
    expect(
      (await repo.list()).map((item) => item.kind),
      contains(NotificationKind.recurringDueSoon),
    );
    store.currentMemberId = 'amina';
    await expectLater(
      repo.savePreference(
        const NotificationPreference(
          householdId: 'household-demo',
          memberId: 'omar',
          dueSoon: false,
        ),
      ),
      throwsA(isA<PermissionDeniedException>()),
    );
    await expectLater(
      repo.markRead(
        'household-demo:omar:household-demo:rent:2026-12-10:recurringDueSoon',
      ),
      throwsA(isA<PermissionDeniedException>()),
    );
    store.currentMemberId = 'omar';
    expect(
      (await repo.list())
          .singleWhere((item) => item.kind == NotificationKind.recurringDueSoon)
          .read,
      isFalse,
    );
  });

  test('marking read keeps the other recipient unread', () async {
    final store = books();
    store.currentMemberId = 'amina';
    addOccurrence(
      store.ledgerFor('household-demo'),
      id: 'household-demo:rent:2026-12-01',
      householdId: 'household-demo',
      due: DateTime(2026, 12, 1),
    );
    final repo = MockNotificationsRepository(store);
    await repo.refreshRecurringReminders(householdId: 'household-demo');
    await repo.markAllRead();
    expect((await repo.list()).every((item) => item.read), isTrue);
    store.currentMemberId = 'omar';
    expect(
      (await repo.list())
          .where((item) => item.isRecurringReminder)
          .every((item) => item.read),
      isFalse,
    );
  });

  test('a failed reminder save rolls back and the next refresh retries', () async {
    final store = books();
    store.currentMemberId = 'amina';
    addOccurrence(
      store.ledgerFor('household-demo'),
      id: 'household-demo:rent:2026-12-01',
      householdId: 'household-demo',
      due: DateTime(2026, 12, 1),
    );
    final before = store.ledgerFor('household-demo').notifications.length;
    store.writeBooks = () async => throw StateError('disk');
    final repo = MockNotificationsRepository(store);
    await expectLater(
      repo.refreshRecurringReminders(householdId: 'household-demo'),
      throwsA(isA<StateError>()),
    );
    expect(store.ledgerFor('household-demo').notifications, hasLength(before));
    store.writeBooks = null;
    expect(await repo.refreshRecurringReminders(householdId: 'household-demo'), 2);
    expect(
      store.ledgerFor('household-demo').notifications.length,
      before + 2,
    );
  });

  test('startup creates reminders once and keeps an unknown household out', () async {
    final directory = await Directory.systemTemp.createTemp('salary_notes_');
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final path = '${directory.path}${Platform.pathSeparator}household.db';
    final seeded = await openHouseholdBooks(filePath: path, clock: () => today);
    addOccurrence(
      seeded.store.ledgerFor('household-demo'),
      id: 'household-demo:rent:2026-12-07',
      householdId: 'household-demo',
      due: DateTime(2026, 12, 7),
    );
    seeded.store.ledgerFor('household-demo').notificationPreferences.add(
          const NotificationPreference(
            householdId: 'household-demo',
            memberId: 'amina',
            overdue: false,
          ),
        );
    await seeded.database.saveStore(seeded.store);
    await seeded.database.close();

    final first = await openPersistentStore(filePath: path, clock: () => today);
    addTearDown(first.closeBooks!.call);
    final created = first
        .ledgerFor('household-demo')
        .notifications
        .where((item) => item.isRecurringReminder)
        .toList();
    expect(created, isNotEmpty);
    expect(
      created.where((item) => item.recipientMemberId == 'amina'),
      isEmpty,
    );
    expect(
      created.where((item) => item.recipientMemberId == 'omar'),
      isNotEmpty,
    );
    final count = created.length;
    await first.closeBooks!.call();

    final second = await openPersistentStore(filePath: path, clock: () => today);
    addTearDown(second.closeBooks!.call);
    expect(
      second
          .ledgerFor('household-demo')
          .notifications
          .where((item) => item.isRecurringReminder),
      hasLength(count),
    );
    expect(
      second.ledgerFor('household-demo').notificationPreferences.single.overdue,
      isFalse,
    );
    second.currentMemberId = 'amina';
    await expectLater(
      MockNotificationsRepository(second).refreshRecurringReminders(
        householdId: 'household-missing',
      ),
      throwsA(isA<ValidationException>()),
    );
    expect(second.extraHouseholds.containsKey('household-missing'), isFalse);
  });

  test('schema version 6 gains preferences without dropping notifications', () async {
    final directory = await Directory.systemTemp.createTemp('salary_notes_v6_');
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final path = '${directory.path}${Platform.pathSeparator}household.db';
    final created = await HouseholdDatabase.open(path);
    await created.saveStore(MockHouseholdStore(clock: () => today));
    await created.close();

    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final raw = await openDatabase(path, version: HouseholdDatabase.schemaVersion);
    await raw.execute('DROP TABLE notification_preferences');
    await raw.insert('ledger_records', {
      'household_id': 'household-demo',
      'kind': 'notification',
      'position': 50,
      'record_id': 'legacy-note',
      'body': jsonEncode({
        'id': 'legacy-note',
        'kind': 'requestApproved',
        'actorName': 'Amina Qureshi',
        'subject': 'Rice 10kg',
        'createdAt': '2026-12-08T00:00:00.000',
        'read': true,
      }),
    });
    await raw.setVersion(6);
    await raw.close();

    final upgraded = await HouseholdDatabase.open(path);
    addTearDown(upgraded.close);
    final restored = MockHouseholdStore(clock: () => today);
    await upgraded.loadInto(restored);
    final legacy = restored
        .ledgerFor('household-demo')
        .notifications
        .singleWhere((item) => item.id == 'legacy-note');
    expect(legacy.subject, 'Rice 10kg');
    expect(legacy.read, isTrue);
    expect(legacy.householdId, 'household-demo');
    expect(legacy.kind, NotificationKind.requestApproved);
    restored.ledgerFor('household-demo').notificationPreferences.add(
          const NotificationPreference(
            householdId: 'household-demo',
            memberId: 'amina',
            dueSoon: false,
          ),
        );
    await upgraded.saveStore(restored);
    final again = MockHouseholdStore(clock: () => today);
    await upgraded.loadInto(again);
    expect(again.ledgerFor('household-demo').notificationPreferences.single.dueSoon,
        isFalse);
  });

  testWidgets('the notification center saves a preference and marks one row read',
      (tester) async {
    final store = books();
    store.currentMemberId = 'amina';
    addOccurrence(
      store.ledgerFor('household-demo'),
      id: 'household-demo:rent:2026-12-10',
      householdId: 'household-demo',
      due: DateTime(2026, 12, 10),
    );
    final container = ProviderContainer(
      overrides: [mockStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    await container
        .read(sessionControllerProvider.notifier)
        .signIn('amina', pin: MockAccess.aminaPin);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: NotificationsScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Rent is due soon.'), findsOneWidget);
    expect(find.byKey(const Key('notification-due-soon')), findsOneWidget);

    await tester.tap(find.byKey(const Key('notification-due-soon')));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('Rent is due soon.'), findsNothing);
    expect(
      store.ledgerFor('household-demo').notifications.where(
            (item) =>
                item.recipientMemberId == 'amina' &&
                item.kind == NotificationKind.recurringDueSoon,
          ),
      isNotEmpty,
    );

    final shoes = store
        .ledgerFor('household-demo')
        .notifications
        .singleWhere((item) => item.id == 'note-shoes');
    expect(shoes.read, isFalse);
    await tester.tap(find.byKey(const Key('notification-note-shoes')));
    await tester.pump();
    await tester.pump();
    expect(
      store
          .ledgerFor('household-demo')
          .notifications
          .singleWhere((item) => item.id == 'note-shoes')
          .read,
      isTrue,
    );
  });
}

class _RecordingPort implements LocalNotificationPort {
  _RecordingPort(this.shown);

  final List<String> shown;

  @override
  Future<void> initialize() async {}

  @override
  Future<DeviceNotificationPermission> permissionStatus() async {
    return DeviceNotificationPermission.granted;
  }

  @override
  Future<DeviceNotificationPermission> requestPermission() async {
    return DeviceNotificationPermission.granted;
  }

  @override
  Future<void> show(AppNotification notification) async {
    shown.add(notification.id);
  }

  @override
  Future<void> schedule({
    required int id,
    required String title,
    required String body,
    required DateTime when,
    required String payload,
  }) async {}

  @override
  Future<void> cancel(int id) async {}

  @override
  Future<Set<int>> pendingIds() async => const {};

  @override
  Stream<String> get taps => const Stream.empty();

  @override
  String? takeLaunchPayload() => null;
}
