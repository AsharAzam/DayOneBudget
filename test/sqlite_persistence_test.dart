import 'dart:async';
import 'dart:io';

import 'package:day_one_budget/app/app_bootstrap.dart';
import 'package:day_one_budget/app/persistent_store.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/approvals/domain/approval_record.dart';
import 'package:day_one_budget/features/family_permissions/data/permissions_repository.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/salary_planner/data/actual_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/independent_salary_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_settings_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/session/data/session_repository.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('startup restores saved books and does not seed a second household', () async {
    final desk = await _desk();
    final salary = MockIndependentSalaryRepository(desk.books.store);
    final amina = _amina(desk.books.store);
    await salary.scheduleSalaryChange(
      actor: amina,
      memberId: 'amina',
      amount: 260000,
      salaryDay: 7,
      effectiveFrom: DateTime(2026, 12, 8),
    );
    await desk.books.database.close();

    final restored = await openPersistentStore(
      filePath: desk.path,
      clock: _clock,
    );
    addTearDown(() async {
      await restored.closeBooks?.call();
    });
    expect(restored.household.id, 'household-demo');
    expect(restored.extraHouseholds, isEmpty);
    expect(restored.members, hasLength(4));
    expect(restored.household.earners.single.expectedAmount, 260000);
    expect(restored.household.earners.single.salaryDay, 7);
    expect(
      restored.ledgerFor('household-demo').requests.map((item) => item.id),
      containsAll(['req-shoes', 'req-rice', 'req-filter']),
    );

    await restored.closeBooks!.call();
    final again = await openPersistentStore(filePath: desk.path, clock: _clock);
    addTearDown(() async {
      await again.closeBooks?.call();
    });
    expect(again.members.map((member) => member.id).toSet(), hasLength(4));
    expect(again.household.earners, hasLength(1));
    expect(again.extraHouseholds, isEmpty);
    expect(again.ledgerFor('household-demo').requests, hasLength(3));
  });

  test('repository writes survive closing and reopening the database', () async {
    final desk = await _desk();
    final store = desk.books.store;
    store.currentMemberId = 'amina';
    final amina = _amina(store);
    final salary = MockIndependentSalaryRepository(store);
    final planner = MockSalaryPlannerRepository(store);
    final settings = MockSalarySettingsRepository(store);

    final plan = await planner.currentPlan();
    expect(plan.cycle.id, '2026-12-07');

    final opened = await salary.openCurrent(actor: amina, earnerId: 'amina');
    expect(opened.id, 'household-demo:amina:2026-12-07');
    expect(opened.frozenAt, isNotNull);

    final monthly = await salary.recordPayment(
      actor: amina,
      earnerId: 'amina',
      amount: 4000,
      receivedDate: DateTime(2026, 12, 9),
    );
    expect(monthly.earnerCycleId, 'household-demo:amina:2026-12-07');

    await salary.scheduleSalaryChange(
      actor: amina,
      memberId: 'amina',
      amount: 50000,
      salaryDay: 7,
      frequency: SalaryFrequency.weekly,
      anchorDate: DateTime(2027, 1, 7),
      effectiveFrom: DateTime(2027, 1, 7),
    );
    final weekly = await salary.recordPayment(
      actor: amina,
      earnerId: 'amina',
      amount: 5000,
      receivedDate: DateTime(2027, 1, 10),
    );
    expect(weekly.earnerCycleId, 'household-demo:amina:weekly:2027-01-07');

    await settings.addEarnerSalary(
      actor: amina,
      memberId: 'omar',
      amount: 70000,
      salaryDay: 8,
    );
    await salary.scheduleSalaryChange(
      actor: amina,
      memberId: 'omar',
      amount: 70000,
      salaryDay: 8,
      frequency: SalaryFrequency.biweekly,
      anchorDate: DateTime(2026, 12, 8),
      effectiveFrom: DateTime(2026, 12, 8),
    );
    final biweekly = await salary.openCurrent(actor: amina, earnerId: 'omar');
    expect(biweekly.id, contains(':biweekly:'));
    expect(biweekly.end.difference(biweekly.start).inDays, 14);

    final frozenTemplates = store
        .ledgerFor('household-demo')
        .recurringSnapshots['2026-12-07']!
        .map((item) => item.templateId)
        .toList();
    store.ledgerFor('household-demo').templates.add(RecurringExpenseTemplate(
          id: 'weekly-market',
          name: 'Market',
          defaultAmount: 2000,
          category: ExpenseCategory.groceries,
          frequency: RecurrenceFrequency.weekly,
          anchorDate: DateTime(2026, 12, 1),
        ));
    await store.persist();

    final restored = await _reload(desk);
    final book = restored.store.ledgerFor('household-demo');
    final aminaProfile = restored.store.household.earners
        .singleWhere((item) => item.memberId == 'amina');
    expect(aminaProfile.expectedAmount, 250000);
    expect(aminaProfile.salaryDay, 7);
    expect(aminaProfile.frequency, SalaryFrequency.monthly);
    expect(book.earnerCycles['household-demo:amina:2026-12-07']!.frequency,
        SalaryFrequency.monthly);
    expect(book.earnerCycles['household-demo:amina:2026-12-07']!.frozenAt, isNotNull);
    expect(
      book.earnerCycles['household-demo:amina:weekly:2027-01-07']!.expectedSalary,
      50000,
    );
    expect(
      book.earnerCycles['household-demo:amina:weekly:2027-01-07']!.end,
      DateTime(2027, 1, 14),
    );
    expect(book.earnerCycles[biweekly.id]!.id, biweekly.id);
    expect(book.earnerCycles[biweekly.id]!.frequency, SalaryFrequency.biweekly);
    expect(book.earnerCycles[biweekly.id]!.start, biweekly.start);
    expect(book.earnerCycles[biweekly.id]!.end, biweekly.end);
    expect(book.recordedCycles['2026-12-07']!.id, '2026-12-07');
    expect(book.salaryPayments, hasLength(2));
    final weeklyRevision = book.salaryRevisions.lastWhere(
      (item) =>
          item.memberId == 'amina' && item.frequency == SalaryFrequency.weekly,
    );
    expect(weeklyRevision.anchorDate, DateTime(2027, 1, 7));
    expect(weeklyRevision.amount, 50000);
    expect(
      book.recurringSnapshots['2026-12-07']!.map((item) => item.templateId),
      frozenTemplates,
    );
    expect(frozenTemplates, isNot(contains('weekly-market')));
    expect(book.templates.map((item) => item.id), contains('weekly-market'));
    final omar = restored.store.household.earners
        .singleWhere((item) => item.memberId == 'omar');
    expect(omar.frequency, SalaryFrequency.biweekly);
    expect(omar.anchorDate, DateTime(2026, 12, 8));
    expect(omar.expectedAmount, 70000);
    expect(restored.store.household.salaryDay, 7);
  });

  test('recurring occurrences are not duplicated after reload', () async {
    final desk = await _desk();
    final store = desk.books.store;
    final amina = _amina(store);
    final salary = MockIndependentSalaryRepository(store);
    store.ledgerFor('household-demo').templates.add(RecurringExpenseTemplate(
          id: 'weekly-market',
          name: 'Market',
          defaultAmount: 2000,
          category: ExpenseCategory.groceries,
          frequency: RecurrenceFrequency.weekly,
          anchorDate: DateTime(2026, 12, 1),
        ));
    store.ledgerFor('household-demo').templates.add(RecurringExpenseTemplate(
          id: 'biweekly-fuel',
          name: 'Fuel',
          defaultAmount: 3000,
          category: ExpenseCategory.transport,
          frequency: RecurrenceFrequency.biweekly,
          anchorDate: DateTime(2026, 12, 1),
        ));
    store.ledgerFor('household-demo').templates.add(RecurringExpenseTemplate(
          id: 'daily-milk',
          name: 'Milk',
          defaultAmount: 200,
          category: ExpenseCategory.groceries,
          frequency: RecurrenceFrequency.daily,
          anchorDate: DateTime(2026, 12, 1),
        ));
    final first = await salary.ensureOccurrences(
      actor: amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    final restored = await _reload(desk);
    final second = await MockIndependentSalaryRepository(restored.store)
        .ensureOccurrences(
      actor: _amina(restored.store),
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(second.map((item) => item.id).toSet(), first.map((item) => item.id).toSet());
    expect(
      restored.store.ledgerFor('household-demo').recurringOccurrences,
      hasLength(first.length),
    );
    expect(
      restored.store
          .ledgerFor('household-demo')
          .templates
          .singleWhere((item) => item.id == 'daily-milk')
          .frequency,
      RecurrenceFrequency.daily,
    );
  });

  test('expenses, reconciliation, income, and balances survive reload', () async {
    final desk = await _desk();
    final store = desk.books.store;
    final amina = _amina(store);
    final salary = MockIndependentSalaryRepository(store);
    final expenses = MockActualExpenseRepository(store);
    store.ledgerFor('household-demo').allocations.add(AllocationHold(
          id: 'hold-shoes',
          requestId: 'req-shoes',
          cycleId: '2026-12-07',
          estimatedAmount: 4500,
          createdAt: DateTime(2026, 12, 8),
        ));
    final expense = await expenses.create(
      actor: amina,
      title: 'School shoes',
      amount: 4000,
      category: ExpenseCategory.education,
      expenseDate: DateTime(2026, 12, 9),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
      linkedAllocationId: 'hold-shoes',
    );
    final pending = await salary.recordOtherIncome(
      actor: amina,
      kind: OtherIncomeKind.gift,
      amount: 8000,
      receivedDate: DateTime(2026, 12, 20),
      expectedDate: DateTime(2026, 12, 20),
      status: OtherIncomeStatus.expected,
      title: 'Gift',
    );
    expect(pending.receivedDate, isNull);
    await salary.editOtherIncome(
      actor: amina,
      incomeId: pending.id,
      amount: 8000,
      status: OtherIncomeStatus.received,
      receivedDate: DateTime(2026, 12, 11),
    );
    await salary.recordSavings(
      actor: amina,
      amount: 1500,
      date: DateTime(2026, 12, 8),
    );
    expect(store.ledgerFor('household-demo').openingBalance, isNull);
    await salary.setOpeningBalance(actor: amina, amount: 0);

    final restored = await _reload(desk);
    final book = restored.store.ledgerFor('household-demo');
    final savedExpense = book.actualExpenses.single;
    expect(savedExpense.id, expense.id);
    expect(savedExpense.amount, 4000);
    expect(savedExpense.linkedAllocationId, 'hold-shoes');
    expect(book.allocations.single.id, 'hold-shoes');
    expect(book.allocations.single.estimatedAmount, 4500);
    final income = book.otherIncomes.single;
    expect(income.status, OtherIncomeStatus.received);
    expect(income.receivedDate, DateTime(2026, 12, 11));
    expect(income.expectedDate, DateTime(2026, 12, 20));
    expect(book.savingsContributions.single.amount, 1500);
    expect(book.savingsContributions.single.cycleId, '2026-12-07');
    expect(book.openingBalance, 0);

    await MockIndependentSalaryRepository(restored.store).setOpeningBalance(
      actor: _amina(restored.store),
      amount: null,
    );
    final cleared = await _reload(desk..books = restored);
    expect(cleared.store.ledgerFor('household-demo').openingBalance, isNull);
  });

  test('household switching does not leak records and logout keeps them', () async {
    final desk = await _desk();
    final store = desk.books.store;
    store.members.add(const HouseholdMember(
      id: 'user-khan',
      name: 'Sana Khan',
      role: AppRole.earner,
      permissions: FamilyPermissions.earnerAdmin,
      householdId: 'household-khan',
      pinDigest: 'khan-pin',
    ));
    store.createHousehold(
      id: 'household-khan',
      name: 'Khan House',
      country: 'Pakistan',
      currencyCode: 'PKR',
      founderId: 'user-khan',
      founderName: 'Sana Khan',
    );
    await store.persist();
    store.currentMemberId = 'amina';
    final salary = MockIndependentSalaryRepository(store);
    await salary.recordPayment(
      actor: _amina(store),
      earnerId: 'amina',
      amount: 4000,
      receivedDate: DateTime(2026, 12, 9),
    );
    store.currentMemberId = 'user-khan';
    await salary.setOpeningBalance(
      actor: AppSession(member: store.findMember('user-khan')!),
      amount: 900,
    );

    final restored = await _reload(desk);
    expect(restored.store.extraHouseholds['household-khan']!.name, 'Khan House');
    expect(restored.store.extraHouseholds['household-khan']!.salaryAmount, 0);
    expect(restored.store.extraHouseholds['household-khan']!.currencyCode, 'PKR');
    expect(restored.store.ledgerFor('household-demo').salaryPayments, hasLength(1));
    expect(restored.store.ledgerFor('household-demo').openingBalance, isNull);
    expect(restored.store.ledgerFor('household-khan').salaryPayments, isEmpty);
    expect(restored.store.ledgerFor('household-khan').openingBalance, 900);
    expect(
      restored.store.members.where((member) => member.id == 'user-khan'),
      hasLength(1),
    );

    final session = MockSessionRepository(restored.store, MemoryTokenStore());
    await session.signOut();
    final afterLogout = await _reload(desk..books = restored);
    expect(afterLogout.store.currentMemberId, isNull);
    expect(
      afterLogout.store.ledgerFor('household-demo').salaryPayments,
      hasLength(1),
    );
    expect(afterLogout.store.ledgerFor('household-khan').openingBalance, 900);
    expect(afterLogout.store.extraHouseholds.containsKey('household-khan'), isTrue);
  });

  test('permissions still reject a member after reload', () async {
    final desk = await _desk();
    final store = desk.books.store;
    final amina = _amina(store);
    final hira = store.findMember('hira')!;
    await MockPermissionsRepository(store).update(
      actor: amina,
      memberId: 'hira',
      permissions: hira.permissions.copyWith(canViewRequests: false),
    );
    final restored = await _reload(desk);
    final savedHira = restored.store.findMember('hira')!;
    expect(savedHira.permissions.canViewRequests, isFalse);
    expect(savedHira.permissions.canEditSalaryPlan, isFalse);
    expect(savedHira.role, AppRole.householdMember);
    await expectLater(
      MockIndependentSalaryRepository(restored.store).scheduleSalaryChange(
        actor: AppSession(member: savedHira),
        memberId: 'hira',
        amount: 1000,
        salaryDay: 7,
        effectiveFrom: DateTime(2026, 12, 8),
      ),
      throwsA(isA<PermissionDeniedException>()),
    );
  });

  test('a failed save rolls back and keeps the previous books', () async {
    final desk = await _desk();
    final store = desk.books.store;
    final payment = await MockIndependentSalaryRepository(store).recordPayment(
      actor: _amina(store),
      earnerId: 'amina',
      amount: 4000,
      receivedDate: DateTime(2026, 12, 9),
    );
    desk.books.database.failNextSave = true;
    store.ledgerFor('household-demo').openingBalance = 999;
    await expectLater(store.persist(), throwsA(isA<StateError>()));

    final restored = await _reload(desk);
    final book = restored.store.ledgerFor('household-demo');
    expect(book.salaryPayments, hasLength(1));
    expect(book.salaryPayments.single.id, payment.id);
    expect(book.salaryPayments.single.amount, 4000);
    expect(book.openingBalance, isNull);
    expect(book.earnerCycles['household-demo:amina:2026-12-07'], isNotNull);
  });

  testWidgets('startup shows a loading state until the household is ready', (tester) async {
    final gate = Completer<MockHouseholdStore>();
    addTearDown(() {
      if (!gate.isCompleted) gate.completeError(StateError('cancelled'));
    });
    await tester.pumpWidget(
      ProviderScope(
        child: AppBootstrap(openStore: () => gate.future),
      ),
    );
    expect(find.byKey(const Key('household-loading')), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Loading household'), findsOneWidget);
  });

  testWidgets('startup shows an error when the database cannot open', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: AppBootstrap(
          openStore: () async => throw StateError('disk'),
        ),
      ),
    );
    await tester.pump();
    expect(find.byKey(const Key('household-load-error')), findsOneWidget);
    expect(find.text('The household could not be restored.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });
}

DateTime _clock() => DateTime(2026, 12, 8);

AppSession _amina(MockHouseholdStore store) {
  return AppSession(member: store.findMember('amina')!);
}

class _Desk {
  _Desk(this.books, this.path, this.directory);

  OpenedHouseholdBooks books;
  final String path;
  final Directory directory;
}

Future<_Desk> _desk() async {
  final directory = await Directory.systemTemp.createTemp('salary_persist_');
  final path = '${directory.path}${Platform.pathSeparator}household.db';
  final books = await openHouseholdBooks(filePath: path, clock: _clock);
  final desk = _Desk(books, path, directory);
  addTearDown(() async {
    try {
      await desk.books.database.close();
    } catch (_) {}
    if (directory.existsSync()) {
      try {
        directory.deleteSync(recursive: true);
      } catch (_) {}
    }
  });
  return desk;
}

Future<OpenedHouseholdBooks> _reload(_Desk desk) async {
  await desk.books.database.close();
  final books = await openHouseholdBooks(filePath: desk.path, clock: _clock);
  desk.books = books;
  return books;
}
