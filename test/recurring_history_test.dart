import 'dart:io';

import 'package:day_one_budget/app/persistent_store.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/household_database.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/salary_planner/data/independent_salary_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/recurring_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final today = DateTime(2026, 12, 8);
  final november = DateTime(2026, 11);
  final december = DateTime(2026, 12);

  ({
    MockHouseholdStore store,
    RecurringExpenseRepository repo,
    MockIndependentSalaryRepository salary,
    AppSession actor,
  }) memory() {
    final store = MockHouseholdStore(clock: () => today);
    store.currentMemberId = 'amina';
    return (
      store: store,
      repo: RecurringExpenseRepository(store),
      salary: MockIndependentSalaryRepository(store),
      actor: AppSession(member: store.findMember('amina')!),
    );
  }

  Future<RecurringExpenseTemplate> addMonthly(
    RecurringExpenseRepository repo,
    AppSession actor, {
    required String name,
    required int amount,
    required ExpenseCategory category,
    required int dueDay,
    DateTime? start,
  }) {
    return repo.create(
      actor: actor,
      name: name,
      amount: amount,
      category: category,
      frequency: RecurrenceFrequency.monthly,
      startDate: start ?? DateTime(2026, 11, 1),
      dueDay: dueDay,
    );
  }

  test('template amount changes apply only from the edit date', () async {
    final kit = memory();
    final milk = await addMonthly(
      kit.repo,
      kit.actor,
      name: 'Milk',
      amount: 3000,
      category: ExpenseCategory.groceries,
      dueDay: 15,
    );
    final before = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: november,
    );
    expect(before.single.amount, 3000);
    expect(before.single.dueDate, DateTime(2026, 11, 15));

    await kit.repo.update(
      actor: kit.actor,
      templateId: milk.id,
      name: 'Milk',
      amount: 9000,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.monthly,
      startDate: DateTime(2026, 11, 1),
      dueDay: 15,
    );
    final historical = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: november,
    );
    final current = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: december,
    );
    expect(historical.single.amount, 3000);
    expect(current.single.dueDate, DateTime(2026, 12, 15));
    expect(current.single.amount, 9000);
  });

  test('opening a past month after an edit keeps the recorded amount', () async {
    final kit = memory();
    final milk = await addMonthly(
      kit.repo,
      kit.actor,
      name: 'Milk',
      amount: 3000,
      category: ExpenseCategory.groceries,
      dueDay: 15,
    );
    await kit.repo.update(
      actor: kit.actor,
      templateId: milk.id,
      name: 'Milk',
      amount: 9000,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.monthly,
      startDate: DateTime(2026, 11, 1),
      dueDay: 15,
    );
    final first = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: november,
    );
    final second = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: november,
    );
    expect(first.single.amount, 3000);
    expect(second.single.id, first.single.id);
    expect(second.single.amount, 3000);
    expect(
      kit.store.activeLedger.recurringOccurrences
          .where((item) => item.id == first.single.id),
      hasLength(1),
    );
  });

  test('historical title and category stay with the revision', () async {
    final kit = memory();
    final milk = await addMonthly(
      kit.repo,
      kit.actor,
      name: 'Milk',
      amount: 3000,
      category: ExpenseCategory.groceries,
      dueDay: 15,
    );
    await kit.repo.update(
      actor: kit.actor,
      templateId: milk.id,
      name: 'Fibre',
      amount: 3000,
      category: ExpenseCategory.household,
      frequency: RecurrenceFrequency.monthly,
      startDate: DateTime(2026, 11, 1),
      dueDay: 15,
    );
    final historical = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: november,
    );
    final current = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: december,
    );
    expect(historical.single.name, 'Milk');
    expect(historical.single.categoryName, 'groceries');
    expect(current.single.name, 'Fibre');
    expect(current.single.categoryName, 'household');
  });

  test('a frequency change does not rewrite past dues', () async {
    final kit = memory();
    final milk = await kit.repo.create(
      actor: kit.actor,
      name: 'Milk',
      amount: 1000,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.weekly,
      startDate: DateTime(2026, 11, 1),
      anchorDate: DateTime(2026, 11, 1),
    );
    final before = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: november,
    );
    expect(
      before.map((item) => item.dueDate),
      [
        DateTime(2026, 11, 1),
        DateTime(2026, 11, 8),
        DateTime(2026, 11, 15),
        DateTime(2026, 11, 22),
        DateTime(2026, 11, 29),
      ],
    );

    await kit.repo.update(
      actor: kit.actor,
      templateId: milk.id,
      name: 'Fibre',
      amount: 4000,
      category: ExpenseCategory.household,
      frequency: RecurrenceFrequency.monthly,
      startDate: DateTime(2026, 11, 1),
      dueDay: 15,
    );
    final historical = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: november,
    );
    final current = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: december,
    );
    expect(historical.map((item) => item.dueDate), before.map((item) => item.dueDate));
    expect(historical.every((item) => item.amount == 1000), isTrue);
    expect(historical.every((item) => item.name == 'Milk'), isTrue);
    expect(current.map((item) => item.dueDate), [
      DateTime(2026, 12, 6),
      DateTime(2026, 12, 15),
    ]);
    expect(
      current.singleWhere((item) => item.dueDate == DateTime(2026, 12, 6)).amount,
      1000,
    );
    expect(
      current.singleWhere((item) => item.dueDate == DateTime(2026, 12, 15)).name,
      'Fibre',
    );
    expect(
      current.singleWhere((item) => item.dueDate == DateTime(2026, 12, 15)).amount,
      4000,
    );
  });

  test('unknown historical months are marked for review', () async {
    final kit = memory();
    final rows = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: 'rent',
      month: november,
    );
    expect(rows, hasLength(1));
    expect(rows.single.needsReview, isTrue);
    expect(rows.single.amount, 0);
    expect(rows.single.name, 'Not on record');
    expect(rows.single.countsAsCommitment, isFalse);
    expect(rows.single.id, 'household-demo:rent:2026-11:review');
    expect(
      kit.store.activeLedger.recurringOccurrences
          .where((item) => item.templateId == 'rent' && item.dueDate.month == 12),
      isEmpty,
    );
    expect(
      () => kit.repo.markPaid(
        actor: kit.actor,
        occurrenceId: rows.single.id,
        expenseId: 'expense-rent',
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test('a paid occurrence keeps its amount after a later edit', () async {
    final kit = memory();
    final milk = await addMonthly(
      kit.repo,
      kit.actor,
      name: 'Milk',
      amount: 3000,
      category: ExpenseCategory.groceries,
      dueDay: 1,
    );
    final before = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: november,
    );
    await kit.repo.markPaid(
      actor: kit.actor,
      occurrenceId: before.single.id,
      expenseId: 'expense-milk',
    );
    await kit.repo.update(
      actor: kit.actor,
      templateId: milk.id,
      name: 'Fibre',
      amount: 9000,
      category: ExpenseCategory.household,
      frequency: RecurrenceFrequency.monthly,
      startDate: DateTime(2026, 11, 1),
      dueDay: 1,
    );
    final paid = kit.store.activeLedger.recurringOccurrences
        .singleWhere((item) => item.id == before.single.id);
    expect(paid.amount, 3000);
    expect(paid.name, 'Milk');
    expect(paid.paidExpenseId, 'expense-milk');
    expect(paid.needsReview, isFalse);
  });

  test('editing a template does not rewrite a frozen salary snapshot', () async {
    final kit = memory();
    await MockSalaryPlannerRepository(kit.store).currentPlan();
    await kit.repo.update(
      actor: kit.actor,
      templateId: 'rent',
      name: 'Rent',
      amount: 99000,
      category: ExpenseCategory.rent,
      frequency: RecurrenceFrequency.monthly,
      startDate: today,
      dueDay: 7,
    );
    final snapshot = kit.store.activeLedger.recurringSnapshots['2026-12-07']!;
    expect(
      snapshot.singleWhere((item) => item.templateId == 'rent').amount,
      80000,
    );
    expect(
      snapshot.singleWhere((item) => item.templateId == 'rent').name,
      'Rent',
    );
  });

  test('historical generation is idempotent', () async {
    final kit = memory();
    final first = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: 'rent',
      month: november,
    );
    final second = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: 'rent',
      month: november,
    );
    expect(second.single.id, first.single.id);
    expect(second.single.amount, first.single.amount);
    expect(second.single.needsReview, isTrue);
    expect(
      kit.store.activeLedger.recurringOccurrences
          .where((item) => item.id == first.single.id),
      hasLength(1),
    );
  });

  test('unknown historical amounts are not confirmed commitments', () async {
    final kit = memory();
    final past = await kit.salary.cashFlow(
      actor: kit.actor,
      from: DateTime(2026, 11, 1),
      to: DateTime(2026, 11, 30),
    );
    expect(past.unpaidCommitments, 0);
    expect(
      kit.store.activeLedger.recurringOccurrences
          .where((item) => item.dueDate.month == 11)
          .every((item) => item.needsReview && !item.countsAsCommitment),
      isTrue,
    );
    final current = await kit.salary.cashFlow(
      actor: kit.actor,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(current.unpaidCommitments, 172000);
  });

  test('recorded history survives closing and reopening SQLite', () async {
    final directory = await Directory.systemTemp.createTemp('salary_history_');
    final path = '${directory.path}${Platform.pathSeparator}household.db';
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final books = await openHouseholdBooks(filePath: path, clock: () => today);
    final store = books.store;
    store.currentMemberId = 'amina';
    final actor = AppSession(member: store.findMember('amina')!);
    final repo = RecurringExpenseRepository(store);
    final milk = await repo.create(
      actor: actor,
      name: 'Milk',
      amount: 3000,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.monthly,
      startDate: DateTime(2026, 11, 1),
      dueDay: 15,
    );
    await repo.occurrencesForMonth(
      actor: actor,
      templateId: milk.id,
      month: november,
    );
    await repo.occurrencesForMonth(
      actor: actor,
      templateId: 'rent',
      month: november,
    );
    await repo.update(
      actor: actor,
      templateId: milk.id,
      name: 'Milk',
      amount: 9000,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.monthly,
      startDate: DateTime(2026, 11, 1),
      dueDay: 15,
    );
    await books.database.close();

    final restored = await openHouseholdBooks(filePath: path, clock: () => today);
    addTearDown(restored.database.close);
    final ledger = restored.store.ledgerFor('household-demo');
    final historical = ledger.recurringOccurrences
        .where((item) => item.templateId == milk.id && item.dueDate.month == 11);
    expect(historical.single.amount, 3000);
    expect(historical.single.name, 'Milk');
    expect(
      ledger.templateRevisions.where((item) => item.templateId == milk.id),
      hasLength(2),
    );
    final review = ledger.recurringOccurrences
        .singleWhere((item) => item.id == 'household-demo:rent:2026-11:review');
    expect(review.needsReview, isTrue);
    expect(review.amount, 0);
  });

  test('schema version 4 keeps paid rows and does not invent history', () async {
    final directory = await Directory.systemTemp.createTemp('salary_migrate_');
    final path = '${directory.path}${Platform.pathSeparator}household.db';
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final created = await HouseholdDatabase.open(path);
    final store = MockHouseholdStore(clock: () => today);
    store.currentMemberId = 'amina';
    await MockSalaryPlannerRepository(store).currentPlan();
    store.activeLedger.recurringOccurrences.add(RecurringOccurrence(
      id: 'household-demo:rent:2026-12-07',
      householdId: 'household-demo',
      templateId: 'rent',
      name: 'Rent',
      amount: 80000,
      categoryName: 'rent',
      dueDate: DateTime(2026, 12, 7),
      paidExpenseId: 'expense-rent',
    ));
    await created.saveStore(store);
    await created.close();

    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final raw = await openDatabase(path, version: 5);
    await raw.execute('DROP TABLE IF EXISTS recurring_template_revisions');
    await raw.execute(
      'ALTER TABLE recurring_occurrences DROP COLUMN needs_review',
    );
    await raw.execute('ALTER TABLE recurring_occurrences DROP COLUMN review_from');
    await raw.execute('ALTER TABLE recurring_occurrences DROP COLUMN review_until');
    await raw.setVersion(4);
    await raw.close();

    final upgraded = await HouseholdDatabase.open(path);
    addTearDown(upgraded.close);
    final restored = MockHouseholdStore(clock: () => today);
    await upgraded.loadInto(restored);
    final paid = restored.activeLedger.recurringOccurrences.singleWhere(
      (item) => item.id == 'household-demo:rent:2026-12-07',
    );
    expect(paid.needsReview, isFalse);
    expect(paid.paidExpenseId, 'expense-rent');
    expect(paid.amount, 80000);
    expect(restored.activeLedger.templateRevisions, isEmpty);
    expect(
      restored.activeLedger.recurringSnapshots['2026-12-07']!
          .singleWhere((item) => item.templateId == 'rent')
          .amount,
      80000,
    );

    restored.currentMemberId = 'amina';
    restored.writeBooks = () => upgraded.saveStore(restored);
    final actor = AppSession(member: restored.findMember('amina')!);
    final novemberRows = await RecurringExpenseRepository(restored)
        .occurrencesForMonth(
      actor: actor,
      templateId: 'rent',
      month: november,
    );
    expect(novemberRows.single.needsReview, isTrue);
    expect(novemberRows.single.amount, isNot(80000));
    final stillPaid = restored.activeLedger.recurringOccurrences.singleWhere(
      (item) => item.id == 'household-demo:rent:2026-12-07',
    );
    expect(stillPaid.amount, 80000);
    expect(stillPaid.paidExpenseId, 'expense-rent');
  });
}
