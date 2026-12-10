import 'dart:async';
import 'dart:convert';

import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/notifications/data/device_reminder_scheduler.dart';
import 'package:day_one_budget/features/notifications/data/local_notification_port.dart';
import 'package:day_one_budget/features/notifications/data/notification_destination.dart';
import 'package:day_one_budget/features/notifications/data/notifications_repository.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';
import 'package:day_one_budget/features/notifications/presentation/notifications_screen.dart';
import 'package:day_one_budget/features/notifications/presentation/reminder_host.dart';
import 'package:day_one_budget/features/salary_planner/data/recurring_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final today = DateTime(2026, 12, 8);

  MockHouseholdStore books() {
    final store = MockHouseholdStore(clock: () => today);
    store.currentMemberId = 'amina';
    store.activeLedger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-demo:rent:2026-12-10',
      householdId: 'household-demo',
      templateId: 'rent',
      name: 'Rent',
      amount: 80000,
      categoryName: 'rent',
      dueDate: DateTime(2026, 12, 10),
    ));
    store.activeLedger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-demo:rent:2026-12-01',
      householdId: 'household-demo',
      templateId: 'rent',
      name: 'Old rent',
      amount: 80000,
      categoryName: 'rent',
      dueDate: DateTime(2026, 12, 1),
    ));
    return store;
  }

  test('initialization asks once when permission is granted', () async {
    final store = books();
    final port = _MemoryPort();
    final scheduler = DeviceReminderScheduler(store: store, port: port);
    await scheduler.syncAll();
    expect(port.initialized, isTrue);
    expect(port.requests, 1);
    expect(store.deviceNotificationAsked, isTrue);
    expect(port.scheduled, hasLength(1));
    await scheduler.syncAll();
    expect(port.requests, 1);
    expect(port.scheduleCalls, 1);
  });

  test('a denied permission is not requested again and in-app rows remain', () async {
    final store = books();
    final port = _MemoryPort(status: DeviceNotificationPermission.denied);
    final scheduler = DeviceReminderScheduler(store: store, port: port);
    await scheduler.syncAll();
    expect(port.requests, 1);
    expect(port.scheduled, isEmpty);
    await scheduler.syncAll();
    expect(port.requests, 1);
    final repo = MockNotificationsRepository(store, localNotifications: port);
    expect(await repo.refreshRecurringReminders(), greaterThan(0));
    expect((await repo.list()).map((item) => item.subject), contains('Old rent'));
  });

  test('due-soon reminders are scheduled one day before the due date', () async {
    final store = books();
    final port = _MemoryPort();
    await DeviceReminderScheduler(store: store, port: port).syncAll();
    final id = stableNotificationId('household-demo:rent:2026-12-10:dueSoon');
    expect(port.scheduled[id], DateTime(2026, 12, 9, 9));
    expect(port.scheduled.values, isNot(contains(DateTime(2026, 12, 1))));
    final payload = jsonDecode(port.payloads[id]!) as Map<String, dynamic>;
    expect(payload['occurrenceId'], 'household-demo:rent:2026-12-10');
  });

  test('overdue reminders are shown once and are not scheduled again', () async {
    final store = books();
    final port = _MemoryPort();
    final repo = MockNotificationsRepository(store, localNotifications: port);
    expect(await repo.refreshRecurringReminders(), 4);
    expect(port.shown, hasLength(2));
    expect(port.shown.every((id) => id.contains('recurringOverdue')), isTrue);
    await repo.refreshRecurringReminders();
    expect(port.shown, hasLength(2));
    await DeviceReminderScheduler(store: store, port: port).syncAll();
    expect(
      port.scheduled.keys,
      isNot(contains(stableNotificationId(
        'household-demo:rent:2026-12-01:dueSoon',
      ))),
    );
  });

  test('paying, pausing, or archiving cancels the scheduled reminder', () async {
    final store = books();
    final port = _MemoryPort();
    final scheduler = DeviceReminderScheduler(store: store, port: port);
    final repo = RecurringExpenseRepository(
      store,
      onCommitted: scheduler.syncAll,
    );
    final actor = AppSession(member: store.findMember('amina')!);
    await scheduler.syncAll();
    final id = stableNotificationId('household-demo:rent:2026-12-10:dueSoon');
    expect(port.scheduled.containsKey(id), isTrue);

    await repo.markPaid(
      actor: actor,
      occurrenceId: 'household-demo:rent:2026-12-10',
      expenseId: 'expense-rent',
    );
    expect(port.cancelled, contains(id));
    expect(port.scheduled.containsKey(id), isFalse);

    store.activeLedger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-demo:utilities:2026-12-12',
      householdId: 'household-demo',
      templateId: 'utilities',
      name: 'Utilities',
      amount: 15000,
      categoryName: 'utilities',
      dueDate: DateTime(2026, 12, 12),
    ));
    await scheduler.syncAll();
    final utilities = stableNotificationId(
      'household-demo:utilities:2026-12-12:dueSoon',
    );
    expect(port.scheduled.containsKey(utilities), isTrue);
    await repo.pause(actor: actor, templateId: 'utilities');
    expect(port.scheduled.containsKey(utilities), isFalse);

    final utilitiesIndex = store.activeLedger.templates
        .indexWhere((item) => item.id == 'utilities');
    store.activeLedger.templates[utilitiesIndex] =
        store.activeLedger.templates[utilitiesIndex].copyWith(active: true);
    store.activeLedger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-demo:utilities:2026-12-15',
      householdId: 'household-demo',
      templateId: 'utilities',
      name: 'Utilities',
      amount: 15000,
      categoryName: 'utilities',
      dueDate: DateTime(2026, 12, 15),
    ));
    await scheduler.syncAll();
    final later = stableNotificationId(
      'household-demo:utilities:2026-12-15:dueSoon',
    );
    expect(port.scheduled.containsKey(later), isTrue);
    await repo.delete(actor: actor, templateId: 'utilities');
    expect(port.scheduled.containsKey(later), isFalse);
  });

  test('a new due date replaces the previous schedule', () async {
    final store = books();
    final port = _MemoryPort();
    final scheduler = DeviceReminderScheduler(store: store, port: port);
    await scheduler.syncAll();
    final id = stableNotificationId('household-demo:rent:2026-12-10:dueSoon');
    final rows = store.activeLedger.recurringOccurrences;
    final index = rows.indexWhere((item) => item.id == 'household-demo:rent:2026-12-10');
    rows[index] = RecurringOccurrence(
      id: rows[index].id,
      householdId: rows[index].householdId,
      templateId: rows[index].templateId,
      name: rows[index].name,
      amount: rows[index].amount,
      categoryName: rows[index].categoryName,
      dueDate: DateTime(2026, 12, 20),
    );
    await scheduler.syncAll();
    expect(port.scheduled[id], DateTime(2026, 12, 19, 9));
    expect(port.scheduleCalls, 2);
  });

  test('turning due-soon off removes the device reminder', () async {
    final store = books();
    final port = _MemoryPort();
    final scheduler = DeviceReminderScheduler(store: store, port: port);
    await scheduler.syncAll();
    expect(port.scheduled, isNotEmpty);
    for (final member in ['amina', 'omar']) {
      store.activeLedger.notificationPreferences.add(NotificationPreference(
        householdId: 'household-demo',
        memberId: member,
        dueSoon: false,
      ));
    }
    await scheduler.syncAll();
    expect(port.scheduled, isEmpty);
  });

  test('a tapped notification opens the occurrence only for an allowed member', () {
    final store = books();
    final payload = jsonEncode({
      'householdId': 'household-demo',
      'templateId': 'rent',
      'occurrenceId': 'household-demo:rent:2026-12-10',
    });
    final amina = AppSession(member: store.findMember('amina')!);
    expect(
      notificationDestination(payload: payload, session: amina, store: store),
      '${RoutePaths.recurringExpenses}/rent/occurrences',
    );
    final hira = AppSession(member: store.findMember('hira')!);
    expect(
      notificationDestination(payload: payload, session: hira, store: store),
      RoutePaths.notifications,
    );
    store.members.add(const HouseholdMember(
      id: 'east-noor',
      name: 'Noor',
      role: AppRole.earner,
      permissions: FamilyPermissions.earnerAdmin,
      householdId: 'household-east',
    ));
    expect(
      notificationDestination(
        payload: payload,
        session: AppSession(member: store.findMember('east-noor')!),
        store: store,
      ),
      RoutePaths.notifications,
    );
    expect(
      notificationDestination(
        payload: jsonEncode({
          'householdId': 'household-demo',
          'templateId': 'rent',
          'occurrenceId': 'missing',
        }),
        session: amina,
        store: store,
      ),
      RoutePaths.notifications,
    );
  });

  testWidgets('returning to the app synchronizes without a second schedule',
      (tester) async {
    final store = books();
    final port = _MemoryPort();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        mockStoreProvider.overrideWithValue(store),
        localNotificationPortProvider.overrideWithValue(port),
      ],
      child: const ReminderHost(child: SizedBox()),
    ));
    await tester.pump();
    expect(port.scheduleCalls, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(port.scheduleCalls, 1);
    expect(port.requests, 1);
  });

  test('a missed 09:00 reminder is shown once and never scheduled in the past',
      () async {
    final now = DateTime(2026, 12, 9, 10);
    final store = MockHouseholdStore(clock: () => now);
    store.currentMemberId = 'amina';
    store.activeLedger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-demo:rent:2026-12-10',
      householdId: 'household-demo',
      templateId: 'rent',
      name: 'Rent',
      amount: 80000,
      categoryName: 'rent',
      dueDate: DateTime(2026, 12, 10, 23),
    ));
    final before = store.activeLedger.notifications.length;
    final port = _MemoryPort();
    final scheduler = DeviceReminderScheduler(store: store, port: port);
    await scheduler.syncAll();
    expect(port.scheduled, isEmpty);
    expect(port.shown, ['household-demo:rent:2026-12-10:dueSoon']);
    expect(store.activeLedger.notifications, hasLength(before));
    await scheduler.syncAll();
    expect(port.shown, hasLength(1));
    final again = DeviceReminderScheduler(store: store, port: port);
    await again.syncAll();
    expect(port.shown, hasLength(1));
  });

  test('paid and cancelled occurrences do not get a late reminder', () async {
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 9, 10));
    store.currentMemberId = 'amina';
    store.activeLedger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-demo:rent:2026-12-10',
      householdId: 'household-demo',
      templateId: 'rent',
      name: 'Rent',
      amount: 80000,
      categoryName: 'rent',
      dueDate: DateTime(2026, 12, 10),
      paidExpenseId: 'expense-rent',
    ));
    store.activeLedger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-demo:utilities:2026-12-10',
      householdId: 'household-demo',
      templateId: 'utilities',
      name: 'Utilities',
      amount: 15000,
      categoryName: 'utilities',
      dueDate: DateTime(2026, 12, 10),
      status: RecurringOccurrenceStatus.cancelled,
    ));
    final port = _MemoryPort();
    await DeviceReminderScheduler(store: store, port: port).syncAll();
    expect(port.shown, isEmpty);
    expect(port.scheduled, isEmpty);
  });

  test('calendar day and UTC clocks keep the reminder on the day before',
      () async {
    var now = DateTime(2026, 12, 31, 8);
    final store = MockHouseholdStore(clock: () => now);
    store.currentMemberId = 'amina';
    store.activeLedger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-demo:rent:2027-01-01',
      householdId: 'household-demo',
      templateId: 'rent',
      name: 'Rent',
      amount: 80000,
      categoryName: 'rent',
      dueDate: DateTime(2027, 1, 1, 23, 30),
    ));
    final port = _MemoryPort();
    await DeviceReminderScheduler(store: store, port: port).syncAll();
    final id = stableNotificationId('household-demo:rent:2027-01-01:dueSoon');
    expect(port.scheduled[id], DateTime(2026, 12, 31, 9));
    port.scheduled.clear();
    now = DateTime(2026, 12, 31, 10);
    await DeviceReminderScheduler(store: store, port: port).syncAll();
    expect(port.scheduled.containsKey(id), isFalse);
    expect(port.shown, isEmpty);

    final utcNow = DateTime.utc(2026, 12, 9, 8);
    final utcStore = MockHouseholdStore(clock: () => utcNow);
    utcStore.currentMemberId = 'amina';
    utcStore.activeLedger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-demo:rent:2026-12-10',
      householdId: 'household-demo',
      templateId: 'rent',
      name: 'Rent',
      amount: 80000,
      categoryName: 'rent',
      dueDate: DateTime.utc(2026, 12, 10),
    ));
    final utcPort = _MemoryPort();
    await DeviceReminderScheduler(store: utcStore, port: utcPort).syncAll();
    expect(
      utcPort.scheduled[stableNotificationId(
        'household-demo:rent:2026-12-10:dueSoon',
      )],
      DateTime.utc(2026, 12, 9, 9),
    );
  });

  test('the shared phone keeps a reminder when one eligible member turns it off',
      () async {
    final store = books();
    store.currentMemberId = 'hira';
    store.activeLedger.notificationPreferences.add(const NotificationPreference(
      householdId: 'household-demo',
      memberId: 'amina',
      dueSoon: false,
    ));
    final port = _MemoryPort();
    final scheduler = DeviceReminderScheduler(store: store, port: port);
    await scheduler.syncAll();
    expect(port.scheduled, hasLength(1));
    store.activeLedger.notificationPreferences.add(const NotificationPreference(
      householdId: 'household-demo',
      memberId: 'omar',
      dueSoon: false,
    ));
    await scheduler.syncAll();
    expect(port.scheduled, isEmpty);
  });

  test('two households keep distinct reminders and taps stay inside the household',
      () async {
    final store = books();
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
    final rent = store.activeLedger.templates.singleWhere((item) => item.id == 'rent');
    final east = store.ledgerFor('household-east');
    east.templates.add(rent.copyWith());
    east.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-east:rent:2026-12-10',
      householdId: 'household-east',
      templateId: 'rent',
      name: 'East rent',
      amount: 50000,
      categoryName: 'rent',
      dueDate: DateTime(2026, 12, 10),
    ));
    final port = _MemoryPort();
    final scheduler = DeviceReminderScheduler(store: store, port: port);
    await scheduler.syncAll();
    final demoId = stableNotificationId('household-demo:rent:2026-12-10:dueSoon');
    final eastId = stableNotificationId('household-east:rent:2026-12-10:dueSoon');
    expect(demoId, isNot(eastId));
    expect(port.scheduled.keys, containsAll([demoId, eastId]));

    final rows = store.activeLedger.recurringOccurrences;
    final index = rows.indexWhere((item) => item.id == 'household-demo:rent:2026-12-10');
    rows[index] = rows[index].copyWith(paidExpenseId: 'expense-rent');
    await scheduler.syncAll();
    expect(port.scheduled.containsKey(demoId), isFalse);
    expect(port.scheduled.containsKey(eastId), isTrue);

    final payload = jsonEncode({
      'householdId': 'household-east',
      'templateId': 'rent',
      'occurrenceId': 'household-east:rent:2026-12-10',
    });
    final amina = AppSession(member: store.findMember('amina')!);
    expect(
      notificationDestination(payload: payload, session: amina, store: store),
      RoutePaths.notifications,
    );
    final noor = AppSession(member: store.findMember('east-noor')!);
    expect(
      notificationDestination(payload: payload, session: noor, store: store),
      '${RoutePaths.recurringExpenses}/rent/occurrences',
    );
    east.recurringOccurrences.clear();
    expect(
      notificationDestination(payload: payload, session: noor, store: store),
      RoutePaths.notifications,
    );
  });

  testWidgets('the notification list stays available when device alerts are off',
      (tester) async {
    final store = books();
    store.deviceNotificationAsked = true;
    final port = _MemoryPort(status: DeviceNotificationPermission.denied);
    final container = ProviderContainer(
      overrides: [
        mockStoreProvider.overrideWithValue(store),
        localNotificationPortProvider.overrideWithValue(port),
      ],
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
    expect(find.textContaining('Old rent is overdue.'), findsOneWidget);
    expect(
      find.text('Device notifications are off. Reminders still appear in this list.'),
      findsOneWidget,
    );
  });
}

class _MemoryPort implements LocalNotificationPort {
  _MemoryPort({this.status = DeviceNotificationPermission.unknown});

  DeviceNotificationPermission status;
  var initialized = false;
  var requests = 0;
  var scheduleCalls = 0;
  final shown = <String>[];
  final scheduled = <int, DateTime>{};
  final payloads = <int, String>{};
  final cancelled = <int>[];
  final _taps = StreamController<String>.broadcast();
  String? launch;

  @override
  Future<void> initialize() async {
    initialized = true;
  }

  @override
  Future<DeviceNotificationPermission> permissionStatus() async => status;

  @override
  Future<DeviceNotificationPermission> requestPermission() async {
    requests++;
    if (status == DeviceNotificationPermission.unknown) {
      status = DeviceNotificationPermission.granted;
    }
    return status;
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
  }) async {
    scheduleCalls++;
    scheduled[id] = when;
    payloads[id] = payload;
  }

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    scheduled.remove(id);
  }

  @override
  Future<Set<int>> pendingIds() async => scheduled.keys.toSet();

  @override
  Stream<String> get taps => _taps.stream;

  @override
  String? takeLaunchPayload() {
    final value = launch;
    launch = null;
    return value;
  }
}
