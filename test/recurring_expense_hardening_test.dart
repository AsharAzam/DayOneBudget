import 'dart:io';

import 'package:day_one_budget/app/persistent_store.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/household_database.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/salary_planner/data/actual_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/independent_salary_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/recurring_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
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
    ExpenseCategory category = ExpenseCategory.household,
    DateTime? start,
    int? dueDay,
  }) {
    return repo.create(
      actor: actor,
      name: name,
      amount: amount,
      category: category,
      frequency: frequency,
      startDate: start ?? today,
      dueDay: dueDay,
    );
  }

  Future<void> edit(
    RecurringExpenseRepository repo,
    AppSession actor,
    RecurringExpenseTemplate template, {
    String? name,
    int? amount,
    ExpenseCategory? category,
    RecurrenceFrequency? frequency,
    DateTime? start,
    int? dueDay,
  }) {
    return repo.update(
      actor: actor,
      templateId: template.id,
      name: name ?? template.name,
      amount: amount ?? template.defaultAmount.round(),
      category: category ?? template.category,
      frequency: frequency ?? template.frequency,
      startDate: start ?? template.effectiveFrom ?? today,
      dueDay: dueDay ?? template.dueDay,
    );
  }

  test('an amount edit updates future unpaid rows and leaves earlier ones', () async {
    final kit = memory();
    final created = await add(
      kit.repo,
      kit.actor,
      name: 'Tea',
      amount: 120,
      frequency: RecurrenceFrequency.daily,
      start: DateTime(2026, 12, 1),
    );
    await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 10),
    );
    await edit(kit.repo, kit.actor, created, amount: 180);
    final rows = kit.store.activeLedger.recurringOccurrences
        .where((item) => item.templateId == created.id);
    expect(
      rows.singleWhere((item) => item.dueDate == DateTime(2026, 12, 7)).amount,
      120,
    );
    expect(
      rows.singleWhere((item) => item.dueDate == DateTime(2026, 12, 8)).amount,
      180,
    );
    expect(
      rows.singleWhere((item) => item.dueDate == DateTime(2026, 12, 8)).id,
      'household-demo:${created.id}:2026-12-08',
    );
  });

  test('a title edit updates future unpaid rows only', () async {
    final kit = memory();
    final created = await add(
      kit.repo,
      kit.actor,
      name: 'Tea',
      amount: 120,
      frequency: RecurrenceFrequency.daily,
      start: DateTime(2026, 12, 1),
    );
    await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 10),
    );
    await edit(kit.repo, kit.actor, created, name: 'Green tea');
    final rows = kit.store.activeLedger.recurringOccurrences
        .where((item) => item.templateId == created.id);
    expect(
      rows.singleWhere((item) => item.dueDate == DateTime(2026, 12, 7)).name,
      'Tea',
    );
    expect(
      rows.singleWhere((item) => item.dueDate == DateTime(2026, 12, 9)).name,
      'Green tea',
    );
  });

  test('a category edit updates future unpaid rows only', () async {
    final kit = memory();
    final created = await add(
      kit.repo,
      kit.actor,
      name: 'Tea',
      amount: 120,
      frequency: RecurrenceFrequency.daily,
      start: DateTime(2026, 12, 1),
    );
    await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 10),
    );
    await edit(
      kit.repo,
      kit.actor,
      created,
      category: ExpenseCategory.groceries,
    );
    final rows = kit.store.activeLedger.recurringOccurrences
        .where((item) => item.templateId == created.id);
    expect(
      rows.singleWhere((item) => item.dueDate == DateTime(2026, 12, 7)).categoryName,
      'household',
    );
    expect(
      rows.singleWhere((item) => item.dueDate == DateTime(2026, 12, 8)).categoryName,
      'groceries',
    );
  });

  test('a paid occurrence and a frozen snapshot stay unchanged', () async {
    final kit = memory();
    final planner = MockSalaryPlannerRepository(kit.store);
    final before = await planner.currentPlan();
    final created = await add(
      kit.repo,
      kit.actor,
      name: 'Tea',
      amount: 120,
      frequency: RecurrenceFrequency.daily,
    );
    final row = (await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: today,
      to: DateTime(2026, 12, 9),
    )).first;
    await kit.repo.markPaid(
      actor: kit.actor,
      occurrenceId: row.id,
      expenseId: 'expense-tea',
    );
    await edit(kit.repo, kit.actor, created, amount: 200, name: 'Leaf');
    final paid = kit.store.activeLedger.recurringOccurrences
        .singleWhere((item) => item.id == row.id);
    expect(paid.amount, 120);
    expect(paid.name, 'Tea');
    expect(paid.paidExpenseId, 'expense-tea');
    expect(paid.isCancelled, isFalse);
    final later = kit.store.activeLedger.recurringOccurrences
        .singleWhere((item) => item.dueDate == DateTime(2026, 12, 9) && item.templateId == created.id);
    expect(later.amount, 200);
    expect(later.name, 'Leaf');
    expect(
      kit.store.activeLedger.recurringSnapshots[before.cycle.id]!
          .singleWhere((item) => item.templateId == 'rent')
          .amount,
      80000,
    );
  });

  test('changing the due day cancels the old unpaid date and does not duplicate it', () async {
    final kit = memory();
    final created = await add(
      kit.repo,
      kit.actor,
      name: 'Internet',
      amount: 3500,
      frequency: RecurrenceFrequency.monthly,
      dueDay: 8,
    );
    final original = (await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: today,
      to: today,
    )).single;
    await edit(kit.repo, kit.actor, created, dueDay: 15);
    final kept = kit.store.activeLedger.recurringOccurrences
        .singleWhere((item) => item.id == original.id);
    expect(kept.dueDate, today);
    expect(kept.isCancelled, isTrue);
    expect(kept.paidExpenseId, isNull);
    final replacement = kit.store.activeLedger.recurringOccurrences
        .where((item) => item.templateId == created.id && !item.isCancelled);
    expect(replacement.map((item) => item.dueDate), contains(DateTime(2026, 12, 15)));
    expect(
      kit.store.activeLedger.recurringOccurrences.where((item) => item.id == original.id),
      hasLength(1),
    );
  });

  test('pause can keep scheduled rows or cancel future unpaid rows', () async {
    final kit = memory();
    final kept = await add(kit.repo, kit.actor,
        name: 'Tea', amount: 50, frequency: RecurrenceFrequency.daily);
    await kit.repo.occurrences(
      actor: kit.actor,
      templateId: kept.id,
      from: today,
      to: DateTime(2026, 12, 10),
    );
    await kit.repo.pause(actor: kit.actor, templateId: kept.id);
    final afterKeep = await kit.repo.occurrences(
      actor: kit.actor,
      templateId: kept.id,
      from: today,
      to: DateTime(2026, 12, 12),
    );
    expect(afterKeep, hasLength(3));
    expect(afterKeep.every((item) => item.countsAsCommitment), isTrue);

    final dropped = await add(
      kit.repo,
      kit.actor,
      name: 'Milk',
      amount: 80,
      frequency: RecurrenceFrequency.daily,
      start: DateTime(2026, 12, 1),
    );
    final milk = await kit.repo.occurrences(
      actor: kit.actor,
      templateId: dropped.id,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 10),
    );
    final paid = milk.singleWhere((item) => item.dueDate == today);
    await kit.repo.markPaid(
      actor: kit.actor,
      occurrenceId: paid.id,
      expenseId: 'expense-milk',
    );
    await kit.repo.pause(
      actor: kit.actor,
      templateId: dropped.id,
      cancelFutureUnpaid: true,
    );
    final milkRows = kit.store.activeLedger.recurringOccurrences
        .where((item) => item.templateId == dropped.id);
    expect(
      milkRows.singleWhere((item) => item.id == paid.id).isPaid,
      isTrue,
    );
    expect(
      milkRows.singleWhere((item) => item.id == paid.id).isCancelled,
      isFalse,
    );
    expect(
      milkRows.singleWhere((item) => item.dueDate == DateTime(2026, 12, 7)).isCancelled,
      isFalse,
    );
    expect(
      milkRows.singleWhere((item) => item.dueDate == DateTime(2026, 12, 9)).isCancelled,
      isTrue,
    );
    expect(
      () => kit.repo.markPaid(
        actor: kit.actor,
        occurrenceId: milkRows.singleWhere((item) => item.dueDate == DateTime(2026, 12, 9)).id,
        expenseId: 'expense-other',
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test('resume creates later dues without duplicating or reviving cancelled rows', () async {
    final kit = memory();
    final created = await add(kit.repo, kit.actor,
        name: 'Tea', amount: 50, frequency: RecurrenceFrequency.daily);
    final first = await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: today,
      to: DateTime(2026, 12, 10),
    );
    await kit.repo.pause(
      actor: kit.actor,
      templateId: created.id,
      cancelFutureUnpaid: true,
    );
    await kit.repo.resume(actor: kit.actor, templateId: created.id);
    final rows = kit.store.activeLedger.recurringOccurrences
        .where((item) => item.templateId == created.id)
        .toList();
    expect(rows.map((item) => item.id).toSet(), hasLength(rows.length));
    for (final item in first) {
      expect(
        rows.singleWhere((row) => row.id == item.id).isCancelled,
        isTrue,
      );
    }
    expect(
      rows.any((item) => item.dueDate == DateTime(2026, 12, 11) && item.countsAsCommitment),
      isTrue,
    );
  });

  test('the dashboard window is generated once and stays inside the household', () async {
    final kit = memory();
    final first = await kit.repo.upcoming(actor: kit.actor, limit: 3, generate: true);
    final count = kit.store.activeLedger.recurringOccurrences.length;
    final second = await kit.repo.upcoming(actor: kit.actor, limit: 3, generate: true);
    expect(second.map((item) => item.id), first.map((item) => item.id));
    expect(kit.store.activeLedger.recurringOccurrences.length, count);
    expect(first, hasLength(3));
    expect(first.every((item) => item.householdId == 'household-demo'), isTrue);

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
    expect(await kit.repo.upcoming(actor: khan, limit: 3, generate: true), isEmpty);
    expect(
      kit.store.ledgerFor('household-demo').recurringOccurrences.length,
      count,
    );
  });

  test('edited and cancelled rows survive closing the database', () async {
    final directory = await Directory.systemTemp.createTemp('family-budget-harden-');
    final path = '${directory.path}${Platform.pathSeparator}books.db';
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final opened = await openHouseholdBooks(filePath: path, clock: () => today);
    final actor = AppSession(member: opened.store.findMember('amina')!);
    opened.store.currentMemberId = 'amina';
    final repo = RecurringExpenseRepository(opened.store);
    final created = await add(repo, actor,
        name: 'Tea', amount: 50, frequency: RecurrenceFrequency.daily);
    await repo.occurrences(
      actor: actor,
      templateId: created.id,
      from: today,
      to: DateTime(2026, 12, 9),
    );
    await edit(repo, actor, created, amount: 75, name: 'Chai');
    await repo.pause(actor: actor, templateId: created.id, cancelFutureUnpaid: true);
    await opened.database.close();

    final restored = await openHouseholdBooks(filePath: path, clock: () => today);
    addTearDown(restored.database.close);
    final rows = restored.store
        .ledgerFor('household-demo')
        .recurringOccurrences
        .where((item) => item.templateId == created.id);
    expect(rows.every((item) => item.amount == 75 && item.name == 'Chai'), isTrue);
    expect(rows.every((item) => item.isCancelled), isTrue);
    final again = RecurringExpenseRepository(restored.store);
    restored.store.currentMemberId = 'amina';
    final before = rows.length;
    await again.upcoming(actor: actor, limit: 3, generate: true);
    expect(
      restored.store
          .ledgerFor('household-demo')
          .recurringOccurrences
          .where((item) => item.templateId == created.id)
          .where((item) => !item.dueDate.isAfter(DateTime(2026, 12, 9))),
      hasLength(before),
    );
  });

  test('months load history, the current month, and one future month', () async {
    final kit = memory();
    final created = await add(
      kit.repo,
      kit.actor,
      name: 'Tea',
      amount: 40,
      frequency: RecurrenceFrequency.daily,
      start: DateTime(2026, 11, 1),
    );
    final november = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: created.id,
      month: DateTime(2026, 11),
    );
    final december = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: created.id,
      month: DateTime(2026, 12),
    );
    final january = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: created.id,
      month: DateTime(2027, 1),
    );
    expect(november.first.dueDate, DateTime(2026, 11, 1));
    expect(november.last.dueDate, DateTime(2026, 11, 30));
    expect(december.any((item) => item.dueDate == today), isTrue);
    expect(january.first.dueDate, DateTime(2027, 1, 1));
    expect(january, hasLength(31));
    final again = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: created.id,
      month: DateTime(2026, 11),
    );
    expect(again.map((item) => item.id), november.map((item) => item.id));
    expect(
      kit.store.activeLedger.recurringOccurrences
          .where((item) => item.templateId == created.id && item.dueDate.month == 11),
      hasLength(november.length),
    );
  });

  test('cancelled rows are not commitments and a paid expense is counted once', () async {
    final kit = memory();
    final salary = MockIndependentSalaryRepository(kit.store);
    final created = await add(
      kit.repo,
      kit.actor,
      name: 'Tea',
      amount: 500,
      frequency: RecurrenceFrequency.daily,
      start: DateTime(2026, 12, 7),
    );
    final rows = await kit.repo.occurrences(
      actor: kit.actor,
      templateId: created.id,
      from: DateTime(2026, 12, 7),
      to: today,
    );
    final paid = rows.singleWhere((item) => item.dueDate == today);
    final before = await salary.cashFlow(
      actor: kit.actor,
      from: DateTime(2026, 12, 7),
      to: today,
    );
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
      occurrenceId: paid.id,
      expenseId: expense.id,
    );
    await kit.repo.pause(
      actor: kit.actor,
      templateId: created.id,
      cancelFutureUnpaid: true,
    );
    final after = await salary.cashFlow(
      actor: kit.actor,
      from: DateTime(2026, 12, 7),
      to: today,
    );
    expect(after.actualOut - before.actualOut, 500);
    expect(before.unpaidCommitments - after.unpaidCommitments, 500);
    expect(
      after.actualOut + after.unpaidCommitments,
      before.actualOut + before.unpaidCommitments,
    );
    final yesterday = kit.store.activeLedger.recurringOccurrences.singleWhere(
      (item) => item.templateId == created.id && item.dueDate == DateTime(2026, 12, 7),
    );
    expect(yesterday.countsAsCommitment, isTrue);
    expect(after.unpaidCommitments, greaterThanOrEqualTo(500));
  });

  test('a version 3 database keeps paid occurrences and defaults their status', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final directory = await Directory.systemTemp.createTemp('family-budget-v3-');
    final path = '${directory.path}${Platform.pathSeparator}books.db';
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final raw = await openDatabase(
      path,
      version: 3,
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
        await table('earner_salary_cycles', 'household_id TEXT, id TEXT, start_date TEXT');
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
              'effective_from TEXT, effective_until TEXT, preferred_earner_id TEXT, '
              "archived INTEGER NOT NULL DEFAULT 0, note TEXT NOT NULL DEFAULT ''",
        );
        await table(
          'recurring_occurrences',
          'id TEXT PRIMARY KEY, household_id TEXT NOT NULL, position INTEGER NOT NULL, '
              'template_id TEXT NOT NULL, name TEXT NOT NULL, amount INTEGER NOT NULL, '
              'category_name TEXT NOT NULL, due_date TEXT NOT NULL, paid_expense_id TEXT, '
              'preferred_earner_id TEXT',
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
          'archived': 0,
          'note': '',
        });
        await db.insert('recurring_occurrences', {
          'id': 'household-demo:rent:2026-12-07',
          'household_id': 'household-demo',
          'position': 0,
          'template_id': 'rent',
          'name': 'Rent',
          'amount': 80000,
          'category_name': 'rent',
          'due_date': '2026-12-07',
          'paid_expense_id': 'expense-rent',
          'preferred_earner_id': null,
        });
      },
    );
    await raw.close();

    final database = await HouseholdDatabase.open(path);
    final store = MockHouseholdStore(clock: () => today);
    await database.loadInto(store);
    final rent = store.ledgerFor('household-demo').recurringOccurrences.single;
    expect(rent.paidExpenseId, 'expense-rent');
    expect(rent.amount, 80000);
    expect(rent.status, RecurringOccurrenceStatus.scheduled);
    expect(rent.isCancelled, isFalse);
    await database.close();
  });
}
