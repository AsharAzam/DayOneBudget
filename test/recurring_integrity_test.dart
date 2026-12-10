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
import 'package:day_one_budget/features/salary_planner/domain/template_history.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final today = DateTime(2026, 12, 8);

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
    DateTime? start,
    int dueDay = 15,
    String note = '',
  }) {
    return repo.create(
      actor: actor,
      name: name,
      amount: amount,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.monthly,
      startDate: start ?? DateTime(2026, 11, 1),
      dueDay: dueDay,
      note: note,
    );
  }

  List<RecurringTemplateRevision> revisionsFor(
    MockHouseholdStore store,
    String templateId,
  ) {
    return [
      for (final revision in store.activeLedger.templateRevisions)
        if (revision.templateId == templateId) revision,
    ]..sort((a, b) => a.effectiveFrom.compareTo(b.effectiveFrom));
  }

  test('an unpaid historical row is corrected from its revision', () async {
    final kit = memory();
    final milk = await addMonthly(kit.repo, kit.actor, name: 'Milk', amount: 3000);
    final before = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: DateTime(2026, 11),
    );
    final rows = kit.store.activeLedger.recurringOccurrences;
    final index = rows.indexWhere((item) => item.id == before.single.id);
    rows[index] = rows[index].copyWith(name: 'Wrong', amount: 1111);
    final result = await kit.repo.reconcileHistory(householdId: 'household-demo');
    final corrected = kit.store.activeLedger.recurringOccurrences
        .singleWhere((item) => item.id == before.single.id);
    expect(corrected.name, 'Milk');
    expect(corrected.amount, 3000);
    expect(corrected.dueDate, DateTime(2026, 11, 15));
    expect(corrected.needsReview, isFalse);
    expect(result.corrected, 1);
    final again = await kit.repo.reconcileHistory(householdId: 'household-demo');
    expect(again.corrected, 0);
    expect(again.markedForReview, 0);
  });

  test('a paid historical row keeps its stored amount', () async {
    final kit = memory();
    final milk = await addMonthly(kit.repo, kit.actor, name: 'Milk', amount: 3000);
    final before = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: DateTime(2026, 11),
    );
    await kit.repo.markPaid(
      actor: kit.actor,
      occurrenceId: before.single.id,
      expenseId: 'expense-milk',
    );
    final rows = kit.store.activeLedger.recurringOccurrences;
    final index = rows.indexWhere((item) => item.id == before.single.id);
    rows[index] = rows[index].copyWith(amount: 1111, name: 'Wrong');
    final result = await kit.repo.reconcileHistory(householdId: 'household-demo');
    final paid = kit.store.activeLedger.recurringOccurrences
        .singleWhere((item) => item.id == before.single.id);
    expect(paid.amount, 1111);
    expect(paid.name, 'Wrong');
    expect(paid.paidExpenseId, 'expense-milk');
    expect(paid.needsReview, isFalse);
    expect(result.corrected, 0);
    expect(result.preserved, greaterThan(0));
  });

  test('an occurrence outside every revision is marked for review', () async {
    final kit = memory();
    const id = 'household-demo:rent:2026-11-03';
    kit.store.activeLedger.recurringOccurrences.add(RecurringOccurrence(
      id: id,
      householdId: 'household-demo',
      templateId: 'rent',
      name: 'Rent',
      amount: 80000,
      categoryName: 'rent',
      dueDate: DateTime(2026, 11, 3),
    ));
    final result = await kit.repo.reconcileHistory(householdId: 'household-demo');
    final row = kit.store.activeLedger.recurringOccurrences.singleWhere(
      (item) => item.id == id,
    );
    expect(row.needsReview, isTrue);
    expect(row.amount, 80000);
    expect(row.countsAsCommitment, isFalse);
    expect(result.markedForReview, 1);
    final again = await kit.repo.reconcileHistory(householdId: 'household-demo');
    expect(again.markedForReview, 0);
  });

  test('a month can hold a known due and an unknown span', () async {
    final kit = memory();
    final milk = await addMonthly(kit.repo, kit.actor, name: 'Milk', amount: 3000);
    kit.store.activeLedger.templateRevisions
        .removeWhere((item) => item.templateId == milk.id);
    kit.store.activeLedger.templateRevisions.add(templateRevision(
      id: 'rev-milk-late',
      householdId: 'household-demo',
      template: milk,
      effectiveFrom: DateTime(2026, 11, 15),
    ));
    final rows = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: DateTime(2026, 11),
    );
    final known = rows.singleWhere((item) => item.dueDate == DateTime(2026, 11, 15));
    final unknown = rows.singleWhere((item) => item.needsReview);
    expect(known.amount, 3000);
    expect(known.needsReview, isFalse);
    expect(unknown.reviewFrom, DateTime(2026, 11, 1));
    expect(unknown.reviewUntil, DateTime(2026, 11, 15));
    expect(rows.where((item) => item.needsReview), hasLength(1));
    final again = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: DateTime(2026, 11),
    );
    expect(again.where((item) => item.needsReview), hasLength(1));
  });

  test('several unknown days share one review span', () async {
    final kit = memory();
    final milk = await addMonthly(kit.repo, kit.actor, name: 'Milk', amount: 3000);
    kit.store.activeLedger.templateRevisions
        .removeWhere((item) => item.templateId == milk.id);
    kit.store.activeLedger.templateRevisions.add(templateRevision(
      id: 'rev-milk-late',
      householdId: 'household-demo',
      template: milk,
      effectiveFrom: DateTime(2026, 11, 15),
    ));
    final rows = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: DateTime(2026, 11),
    );
    expect(rows.where((item) => item.dueDate.day < 15), hasLength(1));
    final span = rows.singleWhere((item) => item.needsReview);
    expect(span.reviewUntil!.difference(span.reviewFrom!).inDays, 14);
    expect(rows.where((item) => !item.needsReview), hasLength(1));
  });

  test('seeded templates are known from this month and unknown before it', () async {
    final kit = memory();
    final rent = revisionsFor(kit.store, 'rent').single;
    expect(rent.effectiveFrom, DateTime(2026, 12, 1));
    expect(rent.amount, 80000);
    expect(rent.effectiveUntil, isNull);
    final november = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: 'rent',
      month: DateTime(2026, 11),
    );
    expect(november.single.needsReview, isTrue);
    expect(november.single.amount, 0);
    final december = await kit.salary.cashFlow(
      actor: kit.actor,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(december.unpaidCommitments, 172000);
  });

  test('a note-only edit records a revision and an unchanged edit does not', () async {
    final kit = memory();
    final milk = await addMonthly(
      kit.repo,
      kit.actor,
      name: 'Milk',
      amount: 3000,
      note: '',
    );
    expect(revisionsFor(kit.store, milk.id), hasLength(1));
    await kit.repo.update(
      actor: kit.actor,
      templateId: milk.id,
      name: 'Milk',
      amount: 3000,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.monthly,
      startDate: DateTime(2026, 11, 1),
      dueDay: 15,
      note: 'Bring the bill',
    );
    final afterNote = revisionsFor(kit.store, milk.id);
    expect(afterNote, hasLength(2));
    expect(afterNote.first.note, '');
    expect(afterNote.last.note, 'Bring the bill');
    expect(afterNote.first.effectiveUntil, today);
    expect(afterNote.last.effectiveFrom, today);
    await kit.repo.update(
      actor: kit.actor,
      templateId: milk.id,
      name: 'Milk',
      amount: 3000,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.monthly,
      startDate: DateTime(2026, 11, 1),
      dueDay: 15,
      note: 'Bring the bill',
    );
    expect(revisionsFor(kit.store, milk.id), hasLength(2));
  });

  test('same-day edits replace today and leave the closed revision in place', () async {
    final kit = memory();
    final milk = await addMonthly(kit.repo, kit.actor, name: 'Milk', amount: 3000);
    await kit.repo.update(
      actor: kit.actor,
      templateId: milk.id,
      name: 'Milk',
      amount: 4000,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.monthly,
      startDate: DateTime(2026, 11, 1),
      dueDay: 15,
    );
    await kit.repo.update(
      actor: kit.actor,
      templateId: milk.id,
      name: 'Fibre',
      amount: 5000,
      category: ExpenseCategory.household,
      frequency: RecurrenceFrequency.monthly,
      startDate: DateTime(2026, 11, 1),
      dueDay: 15,
    );
    final history = revisionsFor(kit.store, milk.id);
    expect(history, hasLength(2));
    expect(history.first.amount, 3000);
    expect(history.first.effectiveUntil, history.last.effectiveFrom);
    expect(history.last.effectiveFrom, today);
    expect(history.last.effectiveUntil, isNull);
    expect(history.last.amount, 5000);
    expect(history.last.name, 'Fibre');
    expect(history.last.category, ExpenseCategory.household);
  });

  test('revision windows meet and do not overlap', () async {
    final kit = memory();
    final milk = await kit.repo.create(
      actor: kit.actor,
      name: 'Milk',
      amount: 1000,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.daily,
      startDate: today,
    );
    await kit.repo.update(
      actor: kit.actor,
      templateId: milk.id,
      name: 'Milk',
      amount: 1200,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.daily,
      startDate: today,
    );
    await kit.repo.update(
      actor: kit.actor,
      templateId: milk.id,
      name: 'Milk',
      amount: 1400,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.daily,
      startDate: today,
    );
    final history = revisionsFor(kit.store, milk.id);
    expect(history, hasLength(1));
    expect(history.single.amount, 1400);
    expect(history.single.effectiveFrom, today);
    expect(history.single.effectiveUntil, isNull);
  });

  test('repository, store replacement, and salary edits all record revisions', () async {
    final kit = memory();
    final created = await addMonthly(kit.repo, kit.actor, name: 'Milk', amount: 3000);
    expect(revisionsFor(kit.store, created.id), hasLength(1));
    final rentBefore = revisionsFor(kit.store, 'rent').length;
    kit.store.replaceTemplate(const RecurringExpenseTemplate(
      id: 'rent',
      name: 'Rent revised',
      defaultAmount: 99000,
      category: ExpenseCategory.rent,
    ));
    expect(revisionsFor(kit.store, 'rent').length, rentBefore + 1);
    expect(revisionsFor(kit.store, 'rent').last.amount, 99000);
    final plan = await MockSalaryPlannerRepository(kit.store).currentPlan();
    final school = plan.expenses.singleWhere((item) => item.templateId == 'school');
    final schoolBefore = revisionsFor(kit.store, 'school').length;
    await MockSalaryPlannerRepository(kit.store).updateExpense(
      actor: kit.actor,
      expenseId: school.id,
      amount: 26000,
      updateFutureAmount: true,
    );
    expect(revisionsFor(kit.store, 'school').length, schoolBefore + 1);
    expect(
      kit.store.activeLedger.recurringSnapshots['2026-12-07']!
          .singleWhere((item) => item.templateId == 'school')
          .amount,
      25000,
    );
  });

  test('a failed template edit rolls back the revision and the template', () {
    final kit = memory();
    final ledger = kit.store.activeLedger;
    final beforeIds = ledger.templateRevisions.map((item) => item.id).toList();
    final rent = ledger.templates.singleWhere((item) => item.id == 'rent');
    expect(() {
      LedgerTransaction.run(ledger, () {
        recordTemplateRevision(
          revisions: ledger.templateRevisions,
          householdId: 'household-demo',
          previous: rent,
          next: rent.copyWith(name: 'Changed', defaultAmount: 1),
          today: today,
          revisionId: 'revision-failed',
        );
        final index = ledger.templates.indexWhere((item) => item.id == 'rent');
        ledger.templates[index] = rent.copyWith(name: 'Changed', defaultAmount: 1);
        throw const ValidationException('stop');
      });
    }, throwsA(isA<ValidationException>()));
    expect(ledger.templateRevisions.map((item) => item.id), beforeIds);
    expect(ledger.templates.singleWhere((item) => item.id == 'rent').name, 'Rent');
    expect(
      ledger.templates.singleWhere((item) => item.id == 'rent').defaultAmount,
      80000,
    );
  });

  test('resume can keep cancelled rows or restore eligible future dates', () async {
    final kit = memory();
    final tea = await kit.repo.create(
      actor: kit.actor,
      name: 'Tea',
      amount: 50,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.daily,
      startDate: DateTime(2026, 12, 1),
    );
    await kit.repo.occurrences(
      actor: kit.actor,
      templateId: tea.id,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 10),
    );
    final rows = kit.store.activeLedger.recurringOccurrences;
    final historical = rows.indexWhere(
      (item) => item.templateId == tea.id && item.dueDate == DateTime(2026, 12, 7),
    );
    rows[historical] =
        rows[historical].copyWith(status: RecurringOccurrenceStatus.cancelled);
    final paid = rows.singleWhere(
      (item) => item.templateId == tea.id && item.dueDate == today,
    );
    await kit.repo.markPaid(
      actor: kit.actor,
      occurrenceId: paid.id,
      expenseId: 'expense-tea',
    );
    await kit.repo.pause(
      actor: kit.actor,
      templateId: tea.id,
      cancelFutureUnpaid: true,
    );
    await kit.repo.resume(
      actor: kit.actor,
      templateId: tea.id,
      restoreCancelled: false,
    );
    expect(
      kit.store.activeLedger.recurringOccurrences
          .singleWhere((item) => item.templateId == tea.id && item.dueDate == DateTime(2026, 12, 9))
          .isCancelled,
      isTrue,
    );
    await kit.repo.resume(
      actor: kit.actor,
      templateId: tea.id,
      restoreCancelled: true,
    );
    final restored = kit.store.activeLedger.recurringOccurrences
        .where((item) => item.templateId == tea.id);
    expect(
      restored.singleWhere((item) => item.dueDate == DateTime(2026, 12, 7)).isCancelled,
      isTrue,
    );
    expect(
      restored.singleWhere((item) => item.dueDate == today).paidExpenseId,
      'expense-tea',
    );
    expect(
      restored.singleWhere((item) => item.dueDate == today).isCancelled,
      isFalse,
    );
    expect(
      restored.singleWhere((item) => item.dueDate == DateTime(2026, 12, 9)).isCancelled,
      isFalse,
    );
    expect(
      restored.singleWhere((item) => item.dueDate == DateTime(2026, 12, 9)).id,
      'household-demo:${tea.id}:2026-12-09',
    );
  });

  test('a cancelled date that no longer matches the schedule stays cancelled', () async {
    final kit = memory();
    final tea = await kit.repo.create(
      actor: kit.actor,
      name: 'Tea',
      amount: 50,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.daily,
      startDate: today,
    );
    await kit.repo.occurrences(
      actor: kit.actor,
      templateId: tea.id,
      from: today,
      to: DateTime(2026, 12, 10),
    );
    await kit.repo.pause(
      actor: kit.actor,
      templateId: tea.id,
      cancelFutureUnpaid: true,
    );
    await kit.repo.update(
      actor: kit.actor,
      templateId: tea.id,
      name: 'Tea',
      amount: 50,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.monthly,
      startDate: today,
      dueDay: 20,
    );
    await kit.repo.resume(
      actor: kit.actor,
      templateId: tea.id,
      restoreCancelled: true,
    );
    final rows = kit.store.activeLedger.recurringOccurrences
        .where((item) => item.templateId == tea.id);
    expect(rows.singleWhere((item) => item.dueDate == today).isCancelled, isTrue);
    expect(
      rows.singleWhere((item) => item.dueDate == DateTime(2026, 12, 20)).isCancelled,
      isFalse,
    );
  });

  test('resume does not restore a date on or after the end date', () async {
    final kit = memory();
    final tea = await kit.repo.create(
      actor: kit.actor,
      name: 'Tea',
      amount: 50,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.daily,
      startDate: today,
      endDate: DateTime(2026, 12, 12),
    );
    await kit.repo.occurrences(
      actor: kit.actor,
      templateId: tea.id,
      from: today,
      to: DateTime(2026, 12, 11),
    );
    await kit.repo.pause(
      actor: kit.actor,
      templateId: tea.id,
      cancelFutureUnpaid: true,
    );
    await kit.repo.update(
      actor: kit.actor,
      templateId: tea.id,
      name: 'Tea',
      amount: 50,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.daily,
      startDate: today,
      endDate: DateTime(2026, 12, 10),
    );
    await kit.repo.resume(
      actor: kit.actor,
      templateId: tea.id,
      restoreCancelled: true,
    );
    final rows = kit.store.activeLedger.recurringOccurrences
        .where((item) => item.templateId == tea.id);
    expect(rows.singleWhere((item) => item.dueDate == DateTime(2026, 12, 9)).isCancelled, isFalse);
    expect(rows.singleWhere((item) => item.dueDate == DateTime(2026, 12, 10)).isCancelled, isTrue);
    expect(rows.singleWhere((item) => item.dueDate == DateTime(2026, 12, 11)).isCancelled, isTrue);
  });

  test('reconciliation and resume stay inside the active household', () async {
    final kit = memory();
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
    kit.store.ledgerFor('household-khan').recurringOccurrences.add(RecurringOccurrence(
      id: 'household-khan:rent:2026-11-03',
      householdId: 'household-khan',
      templateId: 'rent',
      name: 'Rent',
      amount: 5000,
      categoryName: 'rent',
      dueDate: DateTime(2026, 11, 3),
    ));
    await kit.repo.reconcileHistory(householdId: 'household-demo');
    final khanRow = kit.store
        .ledgerFor('household-khan')
        .recurringOccurrences
        .single;
    expect(khanRow.amount, 5000);
    expect(khanRow.needsReview, isFalse);
    kit.store.currentMemberId = 'user-khan';
    final khan = AppSession(member: kit.store.findMember('user-khan')!);
    expect(
      () => kit.repo.resume(actor: khan, templateId: 'rent'),
      throwsA(isA<ValidationException>()),
    );
  });

  test('cash flow uses corrected history and ignores unknown or cancelled rows', () async {
    final kit = memory();
    final open = await kit.salary.cashFlow(
      actor: kit.actor,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(open.unpaidCommitments, 172000);
    final milk = await addMonthly(kit.repo, kit.actor, name: 'Milk', amount: 3000);
    final november = await kit.repo.occurrencesForMonth(
      actor: kit.actor,
      templateId: milk.id,
      month: DateTime(2026, 11),
    );
    final rows = kit.store.activeLedger.recurringOccurrences;
    final index = rows.indexWhere((item) => item.id == november.single.id);
    rows[index] = rows[index].copyWith(amount: 9999);
    await kit.repo.reconcileHistory(householdId: 'household-demo');
    final past = await kit.salary.cashFlow(
      actor: kit.actor,
      from: DateTime(2026, 11, 1),
      to: DateTime(2026, 11, 30),
    );
    expect(past.unpaidCommitments, 3000);
    await kit.repo.delete(actor: kit.actor, templateId: milk.id);
    final expense = await MockActualExpenseRepository(kit.store).create(
      actor: kit.actor,
      title: 'Rent paid',
      amount: 80000,
      category: ExpenseCategory.rent,
      expenseDate: today,
      paymentMethod: ExpensePaymentMethod.bank,
      currencyCode: 'PKR',
    );
    final rent = kit.store.activeLedger.recurringOccurrences.singleWhere(
      (item) => item.templateId == 'rent' && item.dueDate == DateTime(2026, 12, 7),
    );
    await kit.salary.markOccurrencePaid(
      actor: kit.actor,
      occurrenceId: rent.id,
      expenseId: expense.id,
    );
    final tea = await kit.repo.create(
      actor: kit.actor,
      name: 'Tea',
      amount: 50,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.daily,
      startDate: today,
    );
    await kit.repo.occurrences(
      actor: kit.actor,
      templateId: tea.id,
      from: today,
      to: DateTime(2026, 12, 10),
    );
    await kit.repo.pause(
      actor: kit.actor,
      templateId: tea.id,
      cancelFutureUnpaid: true,
    );
    final after = await kit.salary.cashFlow(
      actor: kit.actor,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(after.actualOut, 80000);
    expect(after.unpaidCommitments, 172000 - 80000);
  });

  test('corrected history and review spans survive closing SQLite', () async {
    final directory = await Directory.systemTemp.createTemp('salary_integrity_');
    final path = '${directory.path}${Platform.pathSeparator}household.db';
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final books = await openHouseholdBooks(filePath: path, clock: () => today);
    books.store.currentMemberId = 'amina';
    final actor = AppSession(member: books.store.findMember('amina')!);
    final repo = RecurringExpenseRepository(books.store);
    final milk = await repo.create(
      actor: actor,
      name: 'Milk',
      amount: 3000,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.monthly,
      startDate: DateTime(2026, 11, 1),
      dueDay: 15,
    );
    final november = await repo.occurrencesForMonth(
      actor: actor,
      templateId: milk.id,
      month: DateTime(2026, 11),
    );
    await repo.occurrencesForMonth(
      actor: actor,
      templateId: 'rent',
      month: DateTime(2026, 11),
    );
    final rows = books.store.activeLedger.recurringOccurrences;
    final index = rows.indexWhere((item) => item.id == november.single.id);
    rows[index] = rows[index].copyWith(amount: 1111);
    await repo.reconcileHistory(householdId: 'household-demo');
    await repo.update(
      actor: actor,
      templateId: milk.id,
      name: 'Milk',
      amount: 3000,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.monthly,
      startDate: DateTime(2026, 11, 1),
      dueDay: 15,
      note: 'Bring the bill',
    );
    await books.database.close();

    final restored = await openHouseholdBooks(filePath: path, clock: () => today);
    addTearDown(restored.database.close);
    final ledger = restored.store.ledgerFor('household-demo');
    final historical = ledger.recurringOccurrences.singleWhere(
      (item) => item.id == november.single.id,
    );
    expect(historical.amount, 3000);
    expect(historical.needsReview, isFalse);
    final note = ledger.templateRevisions
        .where((item) => item.templateId == milk.id)
        .singleWhere((item) => item.effectiveUntil == null);
    expect(note.note, 'Bring the bill');
    final review = ledger.recurringOccurrences.singleWhere(
      (item) => item.id == 'household-demo:rent:2026-11:review',
    );
    expect(review.needsReview, isTrue);
    expect(review.reviewFrom, DateTime(2026, 11, 1));
  });

  test('a version 5 database keeps its rows when the new columns arrive', () async {
    final directory = await Directory.systemTemp.createTemp('salary_v5_');
    final path = '${directory.path}${Platform.pathSeparator}household.db';
    addTearDown(() async {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final created = await HouseholdDatabase.open(path);
    final store = MockHouseholdStore(clock: () => today);
    store.currentMemberId = 'amina';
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
    final raw = await openDatabase(path, version: 6);
    await raw.execute(
      'ALTER TABLE recurring_template_revisions DROP COLUMN note',
    );
    await raw.execute(
      'ALTER TABLE recurring_template_revisions DROP COLUMN preferred_earner_id',
    );
    await raw.execute('ALTER TABLE recurring_occurrences DROP COLUMN review_from');
    await raw.execute('ALTER TABLE recurring_occurrences DROP COLUMN review_until');
    await raw.setVersion(5);
    await raw.close();

    final upgraded = await HouseholdDatabase.open(path);
    addTearDown(upgraded.close);
    final restored = MockHouseholdStore(clock: () => today);
    await upgraded.loadInto(restored);
    final paid = restored.activeLedger.recurringOccurrences.singleWhere(
      (item) => item.id == 'household-demo:rent:2026-12-07',
    );
    expect(paid.amount, 80000);
    expect(paid.paidExpenseId, 'expense-rent');
    expect(paid.needsReview, isFalse);
    expect(paid.reviewFrom, isNull);
    final rentRevisions = restored.activeLedger.templateRevisions
        .where((item) => item.templateId == 'rent');
    expect(rentRevisions, hasLength(1));
    expect(rentRevisions.single.note, '');
    expect(rentRevisions.single.amount, 80000);
    restored.currentMemberId = 'amina';
    restored.writeBooks = () => upgraded.saveStore(restored);
    final actor = AppSession(member: restored.findMember('amina')!);
    final repo = RecurringExpenseRepository(restored);
    await repo.occurrencesForMonth(
      actor: actor,
      templateId: 'rent',
      month: DateTime(2026, 11),
    );
    await repo.occurrencesForMonth(
      actor: actor,
      templateId: 'rent',
      month: DateTime(2026, 11),
    );
    expect(
      restored.activeLedger.recurringOccurrences
          .where((item) => item.id == 'household-demo:rent:2026-11:review'),
      hasLength(1),
    );
  });
}
