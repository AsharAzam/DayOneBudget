import 'dart:io';

import 'package:day_one_budget/app/app_bootstrap.dart';
import 'package:day_one_budget/app/day_one_budget_app.dart';
import 'package:day_one_budget/app/persistent_store.dart';
import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/notifications/data/local_notification_port.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/presentation/recurring_expenses_screen.dart';
import 'package:day_one_budget/features/salary_planner/presentation/recurring_occurrences_screen.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final today = DateTime(2026, 12, 8);

  Future<Directory> seedBooks() async {
    final directory = await Directory.systemTemp.createTemp('salary_startup_');
    final path = '${directory.path}${Platform.pathSeparator}household.db';
    final books = await openHouseholdBooks(filePath: path, clock: () => today);
    final store = books.store;
    await MockSalaryPlannerRepository(store).currentPlan();
    final ledger = store.ledgerFor('household-demo');
    ledger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-demo:rent:2026-12-07',
      householdId: 'household-demo',
      templateId: 'rent',
      name: 'Wrong',
      amount: 1111,
      categoryName: 'rent',
      dueDate: DateTime(2026, 12, 7),
    ));
    ledger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-demo:rent:2026-11-03',
      householdId: 'household-demo',
      templateId: 'rent',
      name: 'Rent',
      amount: 80000,
      categoryName: 'rent',
      dueDate: DateTime(2026, 11, 3),
    ));
    ledger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-demo:utilities:2026-12-07',
      householdId: 'household-demo',
      templateId: 'utilities',
      name: 'Wrong utilities',
      amount: 999,
      categoryName: 'utilities',
      dueDate: DateTime(2026, 12, 7),
      paidExpenseId: 'expense-utilities',
    ));
    await books.database.saveStore(store);
    await books.database.close();
    return directory;
  }

  String dbPath(Directory directory) =>
      '${directory.path}${Platform.pathSeparator}household.db';

  RecurringOccurrence row(MockHouseholdStore store, String id) {
    return store.ledgerFor('household-demo').recurringOccurrences.singleWhere(
          (item) => item.id == id,
        );
  }

  test('reconciliation runs after the database restore and can be repeated', () async {
    final directory = await seedBooks();
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final first = await openPersistentStore(
      filePath: dbPath(directory),
      clock: () => today,
    );
    addTearDown(first.closeBooks!.call);
    final rent = row(first, 'household-demo:rent:2026-12-07');
    expect(rent.name, 'Rent');
    expect(rent.amount, 80000);
    expect(rent.needsReview, isFalse);
    final unknown = row(first, 'household-demo:rent:2026-11-03');
    expect(unknown.needsReview, isTrue);
    expect(unknown.amount, 80000);
    final paid = row(first, 'household-demo:utilities:2026-12-07');
    expect(paid.amount, 999);
    expect(paid.paidExpenseId, 'expense-utilities');
    expect(paid.needsReview, isFalse);
    expect(
      first.ledgerFor('household-demo').recurringSnapshots['2026-12-07']!
          .singleWhere((item) => item.templateId == 'rent')
          .amount,
      80000,
    );
    final count = first.ledgerFor('household-demo').recurringOccurrences.length;
    await first.closeBooks!.call();

    final second = await openPersistentStore(
      filePath: dbPath(directory),
      clock: () => today,
    );
    addTearDown(second.closeBooks!.call);
    expect(
      second.ledgerFor('household-demo').recurringOccurrences,
      hasLength(count),
    );
    expect(row(second, 'household-demo:rent:2026-12-07').amount, 80000);
    expect(row(second, 'household-demo:rent:2026-11-03').needsReview, isTrue);
    expect(
      second.ledgerFor('household-demo').recurringOccurrences.where(
            (item) => item.id == 'household-demo:rent:2026-11-03',
          ),
      hasLength(1),
    );
    expect(row(second, 'household-demo:utilities:2026-12-07').amount, 999);
    expect(
      second.ledgerFor('household-demo').recurringSnapshots['2026-12-07']!
          .singleWhere((item) => item.templateId == 'rent')
          .amount,
      80000,
    );
  });

  test('reconciliation does not run before the database opens', () async {
    var reconciled = false;
    await expectLater(
      openPersistentStore(
        open: () async => throw StateError('disk'),
        reconcile: (_) async {
          reconciled = true;
        },
      ),
      throwsA(isA<StateError>()),
    );
    expect(reconciled, isFalse);
  });

  testWidgets('opening recurring screens does not reconcile history', (tester) async {
    final store = MockHouseholdStore(clock: () => today);
    store.currentMemberId = 'amina';
    store.activeLedger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-demo:rent:2026-12-07',
      householdId: 'household-demo',
      templateId: 'rent',
      name: 'Wrong',
      amount: 1111,
      categoryName: 'rent',
      dueDate: DateTime(2026, 12, 7),
    ));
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
        child: const MaterialApp(home: RecurringExpensesScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(
      store.activeLedger.recurringOccurrences
          .singleWhere((item) => item.id == 'household-demo:rent:2026-12-07')
          .amount,
      1111,
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: RecurringOccurrencesScreen(templateId: 'rent'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    final rent = store.activeLedger.recurringOccurrences.singleWhere(
      (item) => item.id == 'household-demo:rent:2026-12-07',
    );
    expect(rent.amount, 1111);
    expect(rent.name, 'Wrong');
    expect(rent.needsReview, isFalse);
  });

  test('a reconciliation failure leaves the books and the next startup retries', () async {
    final directory = await seedBooks();
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final failed = await openPersistentStore(
      filePath: dbPath(directory),
      clock: () => today,
      reconcile: (_) async => throw StateError('reconcile failed'),
    );
    expect(row(failed, 'household-demo:rent:2026-12-07').amount, 1111);
    await failed.closeBooks!.call();

    final retried = await openPersistentStore(
      filePath: dbPath(directory),
      clock: () => today,
    );
    addTearDown(retried.closeBooks!.call);
    expect(row(retried, 'household-demo:rent:2026-12-07').amount, 80000);
    expect(row(retried, 'household-demo:utilities:2026-12-07').amount, 999);
    expect(
      retried.ledgerFor('household-demo').recurringSnapshots['2026-12-07']!
          .singleWhere((item) => item.templateId == 'rent')
          .amount,
      80000,
    );
  });

  testWidgets('a reconciliation failure does not stop startup', (tester) async {
    final books = await tester.runAsync(() async {
      final directory = await Directory.systemTemp.createTemp('salary_startup_ui_');
      addTearDown(() async {
        if (directory.existsSync()) {
          try {
            directory.deleteSync(recursive: true);
          } catch (_) {}
        }
      });
      final opened = await openHouseholdBooks(
        filePath: dbPath(directory),
        clock: () => today,
      );
      addTearDown(() async {
        try {
          await opened.database.close();
        } catch (_) {}
      });
      return opened;
    });
    final restored = books!;
    restored.store.writeBooks = null;
    restored.store.activeLedger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-demo:rent:2026-12-07',
      householdId: 'household-demo',
      templateId: 'rent',
      name: 'Wrong',
      amount: 1111,
      categoryName: 'rent',
      dueDate: DateTime(2026, 12, 7),
    ));
    await tester.pumpWidget(
      ProviderScope(
        child: AppBootstrap(
          notificationPort: const NoopLocalNotificationPort(),
          openStore: () => openPersistentStore(
            open: () async => restored,
            reconcile: (_) async => throw StateError('reconcile failed'),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('household-load-error')), findsNothing);
    expect(find.byType(DayOneBudgetApp), findsOneWidget);
    expect(
      restored.store.activeLedger.recurringOccurrences.single.amount,
      1111,
    );
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);
    await tester.pump();
  });
}
