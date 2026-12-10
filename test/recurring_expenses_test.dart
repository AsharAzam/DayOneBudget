import 'dart:io';

import 'package:day_one_budget/app/persistent_store.dart';
import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/household_database.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/home/domain/home_snapshot.dart';
import 'package:day_one_budget/features/home/presentation/household_dashboard.dart';
import 'package:day_one_budget/features/salary_planner/data/actual_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/independent_salary_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/recurring_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/salary_planner/presentation/recurring_expense_form_screen.dart';
import 'package:day_one_budget/features/salary_planner/presentation/recurring_expenses_screen.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final today = DateTime(2026, 12, 8);

  ({
    MockHouseholdStore store,
    RecurringExpenseRepository repo,
    AppSession actor,
  }) memory() {
    final store = MockHouseholdStore(clock: () => today);
    store.currentMemberId = 'amina';
    return (
      store: store,
      repo: RecurringExpenseRepository(store),
      actor: AppSession(member: store.findMember('amina')!),
    );
  }

  Future<RecurringExpenseTemplate> add(
    RecurringExpenseRepository repo,
    AppSession actor, {
    required String name,
    required int amount,
    required RecurrenceFrequency frequency,
    int? dueDay,
    DateTime? end,
  }) {
    return repo.create(
      actor: actor,
      name: name,
      amount: amount,
      category: ExpenseCategory.household,
      frequency: frequency,
      startDate: today,
      dueDay: dueDay,
      endDate: end,
    );
  }

  RecurringExpenseTemplate sample(
    String id,
    int amount,
    RecurrenceFrequency frequency, {
    bool active = true,
    bool archived = false,
  }) {
    return RecurringExpenseTemplate(
      id: id,
      name: id,
      defaultAmount: amount.toDouble(),
      category: ExpenseCategory.household,
      frequency: frequency,
      active: active,
      archived: archived,
    );
  }

  test('creates daily, weekly, biweekly, and monthly templates', () async {
    final kit = memory();
    final daily = await add(kit.repo, kit.actor,
        name: 'Tea', amount: 120, frequency: RecurrenceFrequency.daily);
    final weekly = await add(kit.repo, kit.actor,
        name: 'Market', amount: 100, frequency: RecurrenceFrequency.weekly);
    final biweekly = await add(kit.repo, kit.actor,
        name: 'Fuel', amount: 200, frequency: RecurrenceFrequency.biweekly);
    final monthly = await add(
      kit.repo,
      kit.actor,
      name: 'Internet',
      amount: 3500,
      frequency: RecurrenceFrequency.monthly,
      dueDay: 15,
    );

    expect(daily.frequency, RecurrenceFrequency.daily);
    expect(daily.anchorDate, today);
    expect(weekly.frequency, RecurrenceFrequency.weekly);
    expect(weekly.anchorDate, today);
    expect(biweekly.frequency, RecurrenceFrequency.biweekly);
    expect(biweekly.anchorDate, today);
    expect(monthly.frequency, RecurrenceFrequency.monthly);
    expect(monthly.dueDay, 15);
    expect(monthly.anchorDate, isNull);
    expect(daily.id, isNotEmpty);
  });

  test('editing a template keeps its id and updates a future unpaid row', () async {
    final kit = memory();
    final created = await add(
      kit.repo,
      kit.actor,
      name: 'Internet',
      amount: 3500,
      frequency: RecurrenceFrequency.monthly,
      dueDay: 8,
    );
    final before = await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: today,
      to: DateTime(2026, 12, 9),
    );
    expect(before, hasLength(1));
    expect(before.single.amount, 3500);

    final edited = await kit.repo.update(
      actor: kit.actor,
      templateId: created.id,
      name: 'Fibre',
      amount: 4000,
      category: created.category,
      frequency: created.frequency,
      startDate: created.effectiveFrom!,
      dueDay: created.dueDay,
    );
    final after = await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: today,
      to: DateTime(2026, 12, 9),
    );
    expect(edited.id, created.id);
    expect(after.single.id, before.single.id);
    expect(after.single.amount, 4000);
    expect(after.single.name, 'Fibre');
    final later = await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: DateTime(2027, 1, 8),
      to: DateTime(2027, 1, 9),
    );
    expect(later.single.amount, 4000);
    expect(later.single.name, 'Fibre');
  });

  test('pause stops new rows and resume continues without duplicates', () async {
    final kit = memory();
    final created = await add(kit.repo, kit.actor,
        name: 'Tea', amount: 120, frequency: RecurrenceFrequency.daily);
    final first = await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: today,
      to: DateTime(2026, 12, 10),
    );
    expect(first, hasLength(3));
    await kit.repo.pause(actor: kit.actor, templateId: created.id);
    final paused = await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: today,
      to: DateTime(2026, 12, 20),
    );
    expect(paused.map((item) => item.id), first.map((item) => item.id));
    expect(
      (await kit.repo.get(actor: kit.actor, templateId: created.id)).isPaused,
      isTrue,
    );

    await kit.repo.resume(actor: kit.actor, templateId: created.id);
    final resumed = await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: today,
      to: DateTime(2026, 12, 11),
    );
    expect(
      resumed.map((item) => item.id).toSet(),
      containsAll(first.map((item) => item.id)),
    );
    expect(resumed, hasLength(4));
    expect(resumed.map((item) => item.id).toSet(), hasLength(resumed.length));
  });

  test('deleting a template keeps its occurrences and drops it from totals', () async {
    final kit = memory();
    final created = await add(kit.repo, kit.actor,
        name: 'Tea', amount: 120, frequency: RecurrenceFrequency.daily);
    final rows = await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: today,
      to: DateTime(2026, 12, 10),
    );
    await kit.repo.delete(actor: kit.actor, templateId: created.id);
    expect(
      (await kit.repo.list(actor: kit.actor)).where((item) => item.id == created.id),
      isEmpty,
    );
    expect(
      kit.store.activeLedger.recurringOccurrences
          .where((item) => item.templateId == created.id),
      hasLength(rows.length),
    );
    final again = await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: today,
      to: DateTime(2026, 12, 20),
    );
    expect(again, hasLength(rows.length));
    final listed = await kit.repo.list(actor: kit.actor);
    expect(
      estimatedMonthlyTotal(listed),
      estimatedMonthlyTotal(
        kit.store.activeLedger.templates.where((item) => !item.archived),
      ),
    );
    expect(estimatedMonthlyTotal([created]), 120 * 365 / 12);
    expect(listed.any((item) => item.id == created.id), isFalse);
  });

  test('monthly estimate converts each frequency and skips paused rows', () {
    final active = [
      sample('tea', 120, RecurrenceFrequency.daily),
      sample('market', 100, RecurrenceFrequency.weekly),
      sample('fuel', 200, RecurrenceFrequency.biweekly),
      sample('rent', 80000, RecurrenceFrequency.monthly),
    ];
    expect(estimatedMonthlyAmount(120, RecurrenceFrequency.daily), 120 * 365 / 12);
    expect(estimatedMonthlyAmount(100, RecurrenceFrequency.weekly), 100 * 52 / 12);
    expect(
      estimatedMonthlyAmount(200, RecurrenceFrequency.biweekly),
      200 * 26 / 12,
    );
    expect(estimatedMonthlyAmount(80000, RecurrenceFrequency.monthly), 80000);
    expect(
      estimatedMonthlyTotal([
        ...active,
        sample('paused', 100, RecurrenceFrequency.weekly, active: false),
      ]),
      estimatedMonthlyTotal(active),
    );
    expect(
      estimatedMonthlyTotal([
        sample('gone', 80000, RecurrenceFrequency.monthly, archived: true),
      ]),
      0,
    );
  });

  test('rejects an empty title, a non-positive amount, and an end before the start', () async {
    final kit = memory();
    expect(
      () => add(kit.repo, kit.actor,
          name: '  ', amount: 10, frequency: RecurrenceFrequency.monthly),
      throwsA(
        isA<ValidationException>().having(
          (error) => error.message,
          'message',
          'Enter an expense title.',
        ),
      ),
    );
    expect(
      () => add(kit.repo, kit.actor,
          name: 'Tea', amount: 0, frequency: RecurrenceFrequency.daily),
      throwsA(
        isA<ValidationException>().having(
          (error) => error.message,
          'message',
          'Enter an amount greater than zero.',
        ),
      ),
    );
    expect(
      () => add(
        kit.repo,
        kit.actor,
        name: 'Tea',
        amount: 10,
        frequency: RecurrenceFrequency.daily,
        end: DateTime(2026, 12, 7),
      ),
      throwsA(
        isA<ValidationException>().having(
          (error) => error.message,
          'message',
          'The end date cannot be earlier than the start date.',
        ),
      ),
    );
  });

  test('occurrence generation is idempotent', () async {
    final kit = memory();
    final created = await add(kit.repo, kit.actor,
        name: 'Tea', amount: 120, frequency: RecurrenceFrequency.daily);
    final first = await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: today,
      to: DateTime(2026, 12, 12),
    );
    final second = await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: today,
      to: DateTime(2026, 12, 12),
    );
    expect(second.map((item) => item.id), first.map((item) => item.id));
    expect(
      kit.store.activeLedger.recurringOccurrences
          .where((item) => item.templateId == created.id),
      hasLength(first.length),
    );
  });

  test('a paid occurrence keeps its expense link when the template changes', () async {
    final kit = memory();
    final created = await add(kit.repo, kit.actor,
        name: 'Tea', amount: 120, frequency: RecurrenceFrequency.daily);
    final row = (await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: today,
      to: today,
    )).single;
    await kit.repo.markPaid(
      actor: kit.actor,
      occurrenceId: row.id,
      expenseId: 'expense-tea',
    );
    await kit.repo.update(
      actor: kit.actor,
      templateId: created.id,
      name: created.name,
      amount: 200,
      category: created.category,
      frequency: created.frequency,
      startDate: created.effectiveFrom!,
    );
    final stored = kit.store.activeLedger.recurringOccurrences
        .singleWhere((item) => item.id == row.id);
    expect(stored.paidExpenseId, 'expense-tea');
    expect(stored.amount, 120);
    expect(
      () => kit.repo.markPaid(
        actor: kit.actor,
        occurrenceId: row.id,
        expenseId: 'expense-other',
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test('editing a template does not rewrite a frozen salary snapshot', () async {
    final kit = memory();
    final planner = MockSalaryPlannerRepository(kit.store);
    final before = await planner.currentPlan();
    final rent = kit.store.activeLedger.templates.singleWhere((item) => item.id == 'rent');
    expect(rent.defaultAmount, 80000);
    await kit.repo.update(
      actor: kit.actor,
      templateId: rent.id,
      name: rent.name,
      amount: 90000,
      category: rent.category,
      frequency: rent.frequency,
      startDate: today,
      dueDay: rent.dueDay,
    );
    final snapshot = kit.store.activeLedger.recurringSnapshots[before.cycle.id]!
        .singleWhere((item) => item.templateId == 'rent');
    expect(snapshot.amount, 80000);
    final again = await planner.currentPlan();
    expect(
      again.expenses.singleWhere((item) => item.templateId == 'rent').amount,
      80000,
    );
  });

  test('only expense managers can change templates, and other households stay hidden', () async {
    final kit = memory();
    final hira = AppSession(member: kit.store.findMember('hira')!);
    expect(
      () => add(kit.repo, hira,
          name: 'Tea', amount: 10, frequency: RecurrenceFrequency.daily),
      throwsA(isA<PermissionDeniedException>()),
    );
    expect(
      () => kit.repo.list(actor: hira),
      throwsA(isA<PermissionDeniedException>()),
    );
    final created = await add(kit.repo, kit.actor,
        name: 'Tea', amount: 10, frequency: RecurrenceFrequency.daily);
    kit.store.members.add(const HouseholdMember(
      id: 'user-khan',
      name: 'Sana Khan',
      role: AppRole.earner,
      permissions: FamilyPermissions.earnerAdmin,
      householdId: 'household-khan',
    ));
    kit.store.createHousehold(
      id: 'household-khan',
      name: 'Khan House',
      country: 'Pakistan',
      currencyCode: 'PKR',
      founderId: 'user-khan',
      founderName: 'Sana Khan',
    );
    kit.store.currentMemberId = 'user-khan';
    final khan = AppSession(member: kit.store.findMember('user-khan')!);
    expect(await kit.repo.list(actor: khan), isEmpty);
    expect(
      kit.store.ledgerFor('household-demo').templates.any((item) => item.id == created.id),
      isTrue,
    );
  });

  test('a paid occurrence is not added again on top of the actual expense', () async {
    final kit = memory();
    final created = await add(kit.repo, kit.actor,
        name: 'Tea', amount: 500, frequency: RecurrenceFrequency.daily);
    final row = (await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: today,
      to: today,
    )).single;
    final salary = MockIndependentSalaryRepository(kit.store);
    final before = await salary.cashFlow(actor: kit.actor, from: today, to: today);
    final expense = await MockActualExpenseRepository(kit.store).create(
      actor: kit.actor,
      title: 'Tea',
      amount: 500,
      category: ExpenseCategory.household,
      expenseDate: today,
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    await kit.repo.markPaid(
      actor: kit.actor,
      occurrenceId: row.id,
      expenseId: expense.id,
    );
    final after = await salary.cashFlow(actor: kit.actor, from: today, to: today);
    expect(after.actualOut - before.actualOut, 500);
    expect(before.unpaidCommitments - after.unpaidCommitments, 500);
    expect(
      after.actualOut + after.unpaidCommitments,
      before.actualOut + before.unpaidCommitments,
    );
  });

  test('templates, pause, and paid links survive closing the database', () async {
    final directory = await Directory.systemTemp.createTemp('family-budget-recurring-');
    final path = '${directory.path}${Platform.pathSeparator}books.db';
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final opened = await openHouseholdBooks(filePath: path, clock: () => today);
    final store = opened.store;
    store.currentMemberId = 'amina';
    final actor = AppSession(member: store.findMember('amina')!);
    final repo = RecurringExpenseRepository(store);
    final created = await add(
      repo,
      actor,
      name: 'Internet',
      amount: 3500,
      frequency: RecurrenceFrequency.monthly,
      dueDay: 15,
      end: DateTime(2027, 6, 1),
    );
    await repo.pause(actor: actor, templateId: created.id);
    final resumed = await repo.resume(actor: actor, templateId: created.id);
    final row = (await repo.occurrences(
      actor: actor,
      templateId: created.id,
      from: DateTime(2026, 12, 15),
      to: DateTime(2026, 12, 15),
    )).single;
    await repo.markPaid(actor: actor, occurrenceId: row.id, expenseId: 'expense-net');
    await opened.database.close();

    final restored = await openHouseholdBooks(filePath: path, clock: () => today);
    addTearDown(restored.database.close);
    final book = restored.store.ledgerFor('household-demo');
    final stored = book.templates.singleWhere((item) => item.id == created.id);
    expect(stored.name, 'Internet');
    expect(stored.defaultAmount, 3500);
    expect(stored.frequency, RecurrenceFrequency.monthly);
    expect(stored.dueDay, 15);
    expect(stored.active, isTrue);
    expect(stored.archived, isFalse);
    expect(dateOnly(stored.effectiveUntil!), DateTime(2027, 6, 1));
    final paid = book.recurringOccurrences.singleWhere((item) => item.id == row.id);
    expect(paid.paidExpenseId, 'expense-net');
    expect(resumed.active, isTrue);
  });

  test('a version 2 database gains the archive columns without losing rent', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final directory = await Directory.systemTemp.createTemp('family-budget-migrate-');
    final path = '${directory.path}${Platform.pathSeparator}books.db';
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final raw = await openDatabase(
      path,
      version: 2,
      onCreate: (db, version) async {
        Future<void> table(String name, String columns) {
          return db.execute('CREATE TABLE $name($columns)');
        }

        await table(
          'households',
          'id TEXT PRIMARY KEY, name TEXT NOT NULL, country TEXT NOT NULL, '
              'currency_code TEXT NOT NULL, salary_day INTEGER NOT NULL, '
              'salary_amount REAL NOT NULL, opening_balance INTEGER',
        );
        for (final name in [
          'earner_salary_configs',
          'salary_revisions',
          'cycle_recurring_snapshots',
          'recurring_occurrences',
          'cycle_expenses',
          'salary_payments',
          'other_incomes',
          'savings_contributions',
          'actual_expenses',
          'financial_audit',
        ]) {
          await table(name, 'household_id TEXT, position INTEGER, id TEXT');
        }
        await table('savings_by_cycle', 'household_id TEXT, cycle_id TEXT, amount REAL');
        await table(
          'earner_salary_cycles',
          'household_id TEXT, id TEXT, start_date TEXT',
        );
        await table(
          'household_salary_cycles',
          'household_id TEXT, id TEXT, start_date TEXT, end_date TEXT, income REAL',
        );
        await table(
          'ledger_records',
          'household_id TEXT, kind TEXT, position INTEGER, record_id TEXT, body TEXT',
        );
        await table(
          'household_members',
          'id TEXT PRIMARY KEY, household_id TEXT, position INTEGER, name TEXT, '
              'role TEXT, pin_digest TEXT, permissions_json TEXT',
        );
        await table('meta', 'key TEXT PRIMARY KEY, value TEXT');
        await table(
          'recurring_templates',
          'household_id TEXT NOT NULL, id TEXT NOT NULL, position INTEGER NOT NULL, '
              'name TEXT NOT NULL, default_amount REAL NOT NULL, category TEXT NOT NULL, '
              'frequency TEXT NOT NULL, due_day INTEGER, anchor_date TEXT, active INTEGER NOT NULL, '
              'effective_from TEXT, effective_until TEXT, preferred_earner_id TEXT',
        );
        await db.insert('households', {
          'id': 'household-demo',
          'name': 'North House',
          'country': 'Pakistan',
          'currency_code': 'PKR',
          'salary_day': 7,
          'salary_amount': 250000,
          'opening_balance': null,
        });
        await db.insert('recurring_templates', {
          'household_id': 'household-demo',
          'position': 0,
          'id': 'rent',
          'name': 'Rent',
          'default_amount': 80000,
          'category': 'rent',
          'frequency': 'monthly',
          'due_day': null,
          'anchor_date': null,
          'active': 1,
          'effective_from': null,
          'effective_until': null,
          'preferred_earner_id': null,
        });
      },
    );
    await raw.close();

    final database = await HouseholdDatabase.open(path);
    final store = MockHouseholdStore(clock: () => today);
    await database.loadInto(store);
    final rent = store.ledgerFor('household-demo').templates.single;
    expect(rent.id, 'rent');
    expect(rent.defaultAmount, 80000);
    expect(rent.archived, isFalse);
    expect(rent.note, '');
    await database.close();
  });

  testWidgets('the recurring list explains when the household has none', (tester) async {
    final store = MockHouseholdStore(clock: () => today);
    store.activeLedger.templates.clear();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [mockStoreProvider.overrideWithValue(store)],
        child: const MaterialApp(home: RecurringExpensesScreen()),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('No recurring expenses yet'), findsOneWidget);
    expect(
      find.text('Add your regular bills to keep track of upcoming household commitments.'),
      findsOneWidget,
    );
  });

  testWidgets('the form asks for a title before it saves', (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final store = MockHouseholdStore(clock: () => today);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [mockStoreProvider.overrideWithValue(store)],
        child: const MaterialApp(home: RecurringExpenseFormScreen()),
      ),
    );
    await tester.pump();
    await tester.ensureVisible(find.byKey(RecurringExpenseFormScreen.saveKey));
    await tester.tap(find.byKey(RecurringExpenseFormScreen.saveKey));
    await tester.pump();
    expect(find.text('Enter an expense title.'), findsOneWidget);
  });

  testWidgets('the dashboard lists the next stored recurring payments', (tester) async {
    final store = MockHouseholdStore(clock: () => today);
    store.currentMemberId = 'amina';
    final actor = AppSession(member: store.findMember('amina')!);
    final plan = await MockSalaryPlannerRepository(store).currentPlan();
    final flow = await MockIndependentSalaryRepository(store).cashFlow(
      actor: actor,
      from: today,
      to: today,
    );
    final container = ProviderContainer(
      overrides: [mockStoreProvider.overrideWithValue(store)],
    );
    addTearDown(container.dispose);
    await container
        .read(sessionControllerProvider.notifier)
        .signIn('amina', pin: MockAccess.aminaPin);
    final router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => SingleChildScrollView(
            child: HouseholdDashboardSections(
              data: HomeSnapshot(
                plan: plan,
                requests: const [],
                notifications: const [],
                upcoming: const [],
                cashFlow: flow,
              ),
            ),
          ),
        ),
        GoRoute(
          path: RoutePaths.recurringExpenses,
          builder: (context, state) => const SizedBox.shrink(),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('household-overview')), findsOneWidget);
    expect(
      find.byKey(const Key('upcoming-household-demo:rent:2027-01-07')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('upcoming-recurring-view-all')), findsOneWidget);
    final generated = store.activeLedger.recurringOccurrences.length;
    container.read(householdEpochProvider.notifier).bump();
    await tester.pump();
    await tester.pump();
    expect(store.activeLedger.recurringOccurrences.length, generated);
  });
}
