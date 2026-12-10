import 'package:day_one_budget/app/router/route_guard.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/reports/data/reports_repository.dart';
import 'package:day_one_budget/features/reports/domain/household_report.dart';
import 'package:day_one_budget/features/salary_planner/data/actual_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('purchase history is the actual expense ledger', () async {
    final kit = _kit();
    final created = await kit.expenses.create(
      actor: kit.amina,
      title: 'Market milk',
      amount: 250,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    final list = await kit.expenses.purchases(actor: kit.amina);
    expect(list.purchases.single.expense.id, created.id);
    expect(list.purchases.single.expense.amount, 250);
    expect(list.purchases.single.memberName, 'Amina Qureshi');
    expect(kit.store.actualExpenses.single.id, created.id);
  });

  test('an approved request is not a completed purchase', () async {
    final kit = _kit();
    final shoes = kit.store.requests.singleWhere((item) => item.id == 'req-shoes');
    kit.store.replaceRequest(shoes.copyWith(status: RequestStatus.approved));
    final list = await kit.expenses.purchases(actor: kit.amina);
    expect(list.purchases, isEmpty);
    expect(
      kit.store.requests.any((item) => item.status == RequestStatus.approved),
      isTrue,
    );
  });

  test('purchase search and filters keep the matching expense', () async {
    final kit = _kit();
    await kit.expenses.create(
      actor: kit.amina,
      title: 'Market milk',
      amount: 250,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    await kit.expenses.create(
      actor: kit.omar,
      title: 'School books',
      amount: 1800,
      category: ExpenseCategory.education,
      expenseDate: DateTime(2026, 11, 10),
      paymentMethod: ExpensePaymentMethod.card,
      currencyCode: 'PKR',
    );
    final milk = await kit.expenses.purchases(actor: kit.amina, search: 'milk');
    expect(milk.purchases.single.expense.title, 'Market milk');
    final books = await kit.expenses.purchases(
      actor: kit.amina,
      category: ExpenseCategory.education,
      paymentMethod: ExpensePaymentMethod.card,
      memberId: 'omar',
      cycleId: '2026-11-07',
    );
    expect(books.purchases.single.expense.title, 'School books');
    final ranged = await kit.expenses.purchases(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(ranged.purchases.single.expense.title, 'Market milk');
    final none = await kit.expenses.purchases(actor: kit.amina, search: 'rice jar');
    expect(none.purchases, isEmpty);
  });

  test('category totals match actual expenses and not allocation holds', () async {
    final kit = _kit();
    await kit.expenses.create(
      actor: kit.amina,
      title: 'Milk',
      amount: 250,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    await kit.expenses.create(
      actor: kit.amina,
      title: 'Rice',
      amount: 1000,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 9),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    final report = await kit.reports.load(
      actor: kit.amina,
      range: ReportRange.current,
    );
    expect(report.categoryTotals[ExpenseCategory.groceries], 1250);
    expect(report.actualSpending, 1250);
    expect(report.allocated, 0);
    expect(report.fixedCommitments, isNot(report.actualSpending));
  });

  test('spending trend and income use each cycle budget', () async {
    final kit = _kit();
    await kit.expenses.create(
      actor: kit.amina,
      title: 'November tea',
      amount: 400,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 11, 10),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    await kit.expenses.create(
      actor: kit.amina,
      title: 'December tea',
      amount: 700,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    await kit.planner.confirmSalary(
      actor: kit.amina,
      amount: 100000,
      receivedDate: DateTime(2026, 12, 8),
      earnerMemberId: 'amina',
    );
    final report = await kit.reports.load(
      actor: kit.amina,
      range: ReportRange.last3,
    );
    expect(report.cycles, hasLength(3));
    final november = report.cycles.singleWhere((item) => item.cycle.id == '2026-11-07');
    final december = report.cycles.singleWhere((item) => item.cycle.id == '2026-12-07');
    expect(november.actualSpent, 400);
    expect(december.actualSpent, 700);
    expect(december.expectedSalary, 250000);
    expect(december.salaryReceived, 100000);
    expect(report.receivedIncome, 100000);
    expect(
      report.earners.singleWhere((item) => item.memberId == 'amina').received,
      100000,
    );
  });

  test('flexible balance is the existing cycle budget balance', () async {
    final kit = _kit();
    final budget = await kit.planner.openCycle(null);
    final report = await kit.reports.load(
      actor: kit.amina,
      range: ReportRange.current,
    );
    expect(report.flexible, budget.flexible);
    expect(report.fixedCommitments, budget.fixedExpenses);
    expect(report.savings, budget.savings);
    expect(report.expectedIncome, budget.expectedSalary);
    await kit.expenses.create(
      actor: kit.amina,
      title: 'Snacks',
      amount: 2000,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    final laterBudget = await kit.planner.openCycle(null);
    final later = await kit.reports.load(
      actor: kit.amina,
      range: ReportRange.current,
    );
    expect(later.flexible, laterBudget.flexible);
    expect(later.flexible, budget.flexible - 2000);
  });

  test('an unconfigured household does not invent a salary', () async {
    final kit = _kit();
    kit.store.members.add(
      HouseholdMember(
        id: 'user-khan',
        name: 'Sana Khan',
        role: AppRole.earner,
        permissions: FamilyPermissions.earnerAdmin,
        householdId: 'household-khan',
      ),
    );
    kit.store.createHousehold(
      id: 'household-khan',
      name: 'Khan House',
      country: 'Pakistan',
      currencyCode: 'PKR',
      founderId: 'user-khan',
      founderName: 'Sana Khan',
    );
    final khan = AppSession(member: kit.store.findMember('user-khan')!);
    kit.store.currentMemberId = 'user-khan';
    final report = await kit.reports.load(
      actor: khan,
      range: ReportRange.current,
    );
    expect(kit.store.activeProfile.salaryAmount, 0);
    expect(report.expectedIncome, 0);
    expect(report.receivedIncome, 0);
    expect(report.expectedIncome, isNot(250000));
  });

  test('reports stay inside the household and behind salary permission', () async {
    final kit = _kit();
    await kit.expenses.create(
      actor: kit.amina,
      title: 'North tea',
      amount: 500,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    kit.store.members.add(
      HouseholdMember(
        id: 'user-khan',
        name: 'Sana Khan',
        role: AppRole.earner,
        permissions: FamilyPermissions.earnerAdmin,
        householdId: 'household-khan',
      ),
    );
    kit.store.createHousehold(
      id: 'household-khan',
      name: 'Khan House',
      country: 'Pakistan',
      currencyCode: 'PKR',
      founderId: 'user-khan',
      founderName: 'Sana Khan',
    );
    final khan = AppSession(member: kit.store.findMember('user-khan')!);
    kit.store.currentMemberId = 'user-khan';
    await kit.expenses.create(
      actor: khan,
      title: 'Khan tea',
      amount: 700,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    final khanReport = await kit.reports.load(
      actor: khan,
      range: ReportRange.current,
    );
    kit.store.currentMemberId = 'amina';
    final northReport = await kit.reports.load(
      actor: kit.amina,
      range: ReportRange.current,
    );
    expect(khanReport.actualSpending, 700);
    expect(northReport.actualSpending, 500);

    final hira = AppSession(member: kit.store.findMember('hira')!);
    await _expectError<PermissionDeniedException>(
      kit.reports.load(actor: hira, range: ReportRange.current),
    );
    await _expectError<PermissionDeniedException>(
      kit.expenses.purchases(actor: hira),
    );
    final bookkeeper = AppSession(
      member: HouseholdMember(
        id: 'user-book',
        name: 'Book Keeper',
        role: AppRole.householdMember,
        permissions: FamilyPermissions.none.copyWith(canManageExpenses: true),
        householdId: 'household-demo',
      ),
    );
    kit.store.members.add(bookkeeper.member);
    expect(
      RouteGuard.canAccess(bookkeeper, RoutePaths.reports),
      isFalse,
    );
    expect(
      RouteGuard.canAccess(bookkeeper, RoutePaths.purchaseHistory),
      isTrue,
    );
    expect(RouteGuard.canAccess(hira, RoutePaths.reports), isFalse);
    await _expectError<PermissionDeniedException>(
      kit.reports.load(actor: bookkeeper, range: ReportRange.current),
    );
    final visible = await kit.expenses.purchases(actor: bookkeeper);
    expect(visible.purchases.single.expense.title, 'North tea');
  });

  test('a past report stays put after a future template edit', () async {
    final kit = _kit();
    final before = await kit.reports.load(
      actor: kit.amina,
      range: ReportRange.previous,
    );
    final rentBefore = before.cycles.single.expenses
        .singleWhere((item) => item.templateId == 'rent');
    expect(rentBefore.amount, 80000);
    final fixed = before.fixedCommitments;
    final current = await kit.planner.currentPlan();
    final currentRent =
        current.expenses.singleWhere((item) => item.templateId == 'rent');
    await kit.planner.updateExpense(
      actor: kit.amina,
      expenseId: currentRent.id,
      amount: 90000,
      updateFutureAmount: true,
    );
    final after = await kit.reports.load(
      actor: kit.amina,
      range: ReportRange.previous,
    );
    expect(
      after.cycles.single.expenses
          .singleWhere((item) => item.templateId == 'rent')
          .amount,
      80000,
    );
    expect(after.fixedCommitments, fixed);
    expect(
      kit.store.templates.singleWhere((item) => item.id == 'rent').defaultAmount,
      90000,
    );
  });
}

typedef _Kit = ({
  MockHouseholdStore store,
  MockActualExpenseRepository expenses,
  MockSalaryPlannerRepository planner,
  MockReportsRepository reports,
  AppSession amina,
  AppSession omar,
});

_Kit _kit() {
  final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
  store.currentMemberId = 'amina';
  final planner = MockSalaryPlannerRepository(store);
  return (
    store: store,
    expenses: MockActualExpenseRepository(store),
    planner: planner,
    reports: MockReportsRepository(store, planner),
    amina: AppSession(member: store.findMember('amina')!),
    omar: AppSession(member: store.findMember('omar')!),
  );
}

Future<void> _expectError<T extends Object>(Future<Object?> future) async {
  try {
    await future;
    fail('expected $T');
  } on T {
    return;
  }
}
