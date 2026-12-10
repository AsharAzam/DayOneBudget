import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/features/approvals/domain/approval_record.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/salary_planner/data/actual_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a purchase below an allocation releases the unused reserve', () async {
    final kit = _kit();
    final cycleId = (await kit.planner.openCycle(null)).cycle.id;
    _hold(kit.store, cycleId: cycleId, id: 'hold-lamp', amount: 10000);
    final before = await kit.planner.openCycle(null);
    await _pay(kit, amount: 8000, allocationId: 'hold-lamp');
    final after = await kit.planner.openCycle(null);
    expect(after.flexible, before.flexible + 2000);
    expect(after.extraSpend, -2000);
    expect(after.approvedAllocated, before.approvedAllocated);
    expect(kit.store.allocations.single.estimatedAmount, 10000);
    expect(after.actualSpent, 8000);
  });

  test('a purchase equal to an allocation adds no extra deduction', () async {
    final kit = _kit();
    final cycleId = (await kit.planner.openCycle(null)).cycle.id;
    _hold(kit.store, cycleId: cycleId, id: 'hold-lamp', amount: 10000);
    final before = await kit.planner.openCycle(null);
    await _pay(kit, amount: 10000, allocationId: 'hold-lamp');
    final after = await kit.planner.openCycle(null);
    expect(after.flexible, before.flexible);
    expect(after.extraSpend, 0);
    expect(after.approvedAllocated, 10000);
  });

  test('a purchase above an allocation deducts only the excess', () async {
    final kit = _kit();
    final cycleId = (await kit.planner.openCycle(null)).cycle.id;
    _hold(kit.store, cycleId: cycleId, id: 'hold-lamp', amount: 10000);
    final before = await kit.planner.openCycle(null);
    await _pay(kit, amount: 12000, allocationId: 'hold-lamp');
    final after = await kit.planner.openCycle(null);
    expect(after.flexible, before.flexible - 2000);
    expect(after.extraSpend, 2000);
    expect(after.approvedAllocated, 10000);
    expect(kit.store.allocations.single.estimatedAmount, 10000);
  });

  test('editing an expense reverses the previous reconciliation', () async {
    final kit = _kit();
    final cycleId = (await kit.planner.openCycle(null)).cycle.id;
    _hold(kit.store, cycleId: cycleId, id: 'hold-lamp', amount: 10000);
    final before = await kit.planner.openCycle(null);
    final expense = await _pay(kit, amount: 8000, allocationId: 'hold-lamp');
    expect((await kit.planner.openCycle(null)).flexible, before.flexible + 2000);

    await kit.expenses.update(
      actor: kit.amina,
      expenseId: expense.id,
      title: 'Lamp',
      amount: 12000,
      category: ExpenseCategory.household,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
    );
    final raised = await kit.planner.openCycle(null);
    expect(raised.flexible, before.flexible - 2000);
    expect(raised.extraSpend, 2000);
    expect(kit.store.actualExpenses, hasLength(1));

    await kit.expenses.update(
      actor: kit.amina,
      expenseId: expense.id,
      title: 'Lamp',
      amount: 10000,
      category: ExpenseCategory.household,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
    );
    final matched = await kit.planner.openCycle(null);
    expect(matched.flexible, before.flexible);
    expect(matched.extraSpend, 0);
  });

  test('deleting an expense restores the allocation reserve', () async {
    final kit = _kit();
    final cycleId = (await kit.planner.openCycle(null)).cycle.id;
    _hold(kit.store, cycleId: cycleId, id: 'hold-lamp', amount: 10000);
    final before = await kit.planner.openCycle(null);
    final expense = await _pay(kit, amount: 8000, allocationId: 'hold-lamp');
    await kit.expenses.delete(actor: kit.amina, expenseId: expense.id);
    final restored = await kit.planner.openCycle(null);
    expect(restored.flexible, before.flexible);
    expect(restored.extraSpend, 0);
    expect(restored.actualSpent, 0);
    expect(restored.approvedAllocated, 10000);
    expect(kit.store.actualExpenses, isEmpty);
  });

  test('a scheduled installment payment is not deducted twice', () async {
    final kit = _kit();
    final before = await kit.planner.openCycle(null);
    expect(before.installments, 11500);
    await _pay(kit, amount: 3500, scheduledId: 'plan-internet');
    final after = await kit.planner.openCycle(null);
    expect(after.installments, 11500);
    expect(after.flexible, before.flexible);
    expect(after.extraSpend, 0);
    expect(after.actualSpent, 3500);
    expect(
      kit.store.scheduled.singleWhere((item) => item.id == 'plan-internet').estimatedAmount,
      3500,
    );
  });

  test('an installment underpayment releases the unused reserve', () async {
    final kit = _kit();
    final before = await kit.planner.openCycle(null);
    await _pay(kit, amount: 2000, scheduledId: 'plan-internet');
    final after = await kit.planner.openCycle(null);
    expect(after.flexible, before.flexible + 1500);
    expect(after.extraSpend, -1500);
    expect(after.installments, before.installments);
  });

  test('an installment overpayment deducts only the excess', () async {
    final kit = _kit();
    final before = await kit.planner.openCycle(null);
    final expense = await _pay(kit, amount: 4000, scheduledId: 'plan-internet');
    final over = await kit.planner.openCycle(null);
    expect(over.flexible, before.flexible - 500);
    expect(over.extraSpend, 500);

    await kit.expenses.update(
      actor: kit.amina,
      expenseId: expense.id,
      title: 'Internet bill',
      amount: 2000,
      category: ExpenseCategory.utilities,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.bank,
    );
    expect((await kit.planner.openCycle(null)).flexible, before.flexible + 1500);

    await kit.expenses.delete(actor: kit.amina, expenseId: expense.id);
    final restored = await kit.planner.openCycle(null);
    expect(restored.flexible, before.flexible);
    expect(restored.extraSpend, 0);
  });

  test('one installment cannot be linked to a second expense', () async {
    final kit = _kit();
    await _pay(kit, amount: 3500, scheduledId: 'plan-internet');
    final before = await kit.planner.openCycle(null);
    await _expectError<ValidationException>(
      _pay(kit, amount: 1000, scheduledId: 'plan-internet'),
    );
    expect(kit.store.actualExpenses, hasLength(1));
    expect((await kit.planner.openCycle(null)).flexible, before.flexible);

    final cycleId = before.cycle.id;
    _hold(kit.store, cycleId: cycleId, id: 'hold-lamp', amount: 10000);
    await _pay(kit, amount: 8000, allocationId: 'hold-lamp');
    await _expectError<ValidationException>(
      _pay(kit, amount: 1000, allocationId: 'hold-lamp'),
    );
    expect(
      kit.store.actualExpenses.where((item) => item.linkedAllocationId == 'hold-lamp'),
      hasLength(1),
    );
  });

  test('expense permission does not grant salary-plan editing', () async {
    final kit = _kit();
    final plan = await kit.planner.currentPlan();
    final salaryExpenseId = plan.expenses.first.id;
    kit.store.members.add(
      HouseholdMember(
        id: 'user-book',
        name: 'Book Keeper',
        role: AppRole.householdMember,
        permissions: FamilyPermissions.householdStandard
            .copyWith(canManageExpenses: true),
        householdId: 'household-demo',
      ),
    );
    final book = AppSession(member: kit.store.findMember('user-book')!);
    kit.store.currentMemberId = 'user-book';
    final saved = await kit.expenses.create(
      actor: book,
      title: 'Market',
      amount: 900,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    expect(saved.amount, 900);
    expect(book.permissions.canEditSalaryPlan, isFalse);
    await _expectError<PermissionDeniedException>(
      kit.planner.updateExpense(
        actor: book,
        expenseId: salaryExpenseId,
        amount: 10,
        updateFutureAmount: false,
      ),
    );

    final stored = FamilyPermissions.fromJson({'canEditSalaryPlan': true});
    expect(stored.canManageExpenses, isFalse);
    expect(stored.canEditSalaryPlan, isTrue);
  });

  test('a member without expense permission cannot change expenses', () async {
    final kit = _kit();
    final created = await _pay(kit, amount: 400);
    kit.store.members.add(
      HouseholdMember(
        id: 'user-limited',
        name: 'Limited',
        role: AppRole.householdMember,
        permissions: FamilyPermissions.householdLimited,
        householdId: 'household-demo',
      ),
    );
    final limited = AppSession(member: kit.store.findMember('user-limited')!);
    kit.store.currentMemberId = 'user-limited';
    await _expectError<PermissionDeniedException>(
      kit.expenses.create(
        actor: limited,
        title: 'Snack',
        amount: 100,
        category: ExpenseCategory.groceries,
        expenseDate: DateTime(2026, 12, 8),
        paymentMethod: ExpensePaymentMethod.cash,
        currencyCode: 'PKR',
      ),
    );
    await _expectError<PermissionDeniedException>(
      kit.expenses.update(
        actor: limited,
        expenseId: created.id,
        title: 'Changed',
        amount: 500,
        category: ExpenseCategory.groceries,
        expenseDate: DateTime(2026, 12, 8),
        paymentMethod: ExpensePaymentMethod.cash,
      ),
    );
    await _expectError<PermissionDeniedException>(
      kit.expenses.delete(actor: limited, expenseId: created.id),
    );
    expect(kit.store.actualExpenses.single.amount, 400);
    expect(kit.store.actualExpenses.single.title, 'Lamp');
  });

  test('reconciliation stays inside the household and its salary cycle', () async {
    final kit = _kit();
    final current = await kit.planner.openCycle(null);
    final previous = current.timeline
        .singleWhere((cycle) => cycle.end == current.cycle.start);
    _hold(kit.store, cycleId: previous.id, id: 'hold-old', amount: 10000);
    final currentBefore = await kit.planner.openCycle(null);
    final previousBefore = await kit.planner.openCycle(previous.id);
    await _pay(
      kit,
      amount: 8000,
      allocationId: 'hold-old',
      date: previous.start.add(const Duration(days: 2)),
    );
    expect((await kit.planner.openCycle(null)).flexible, currentBefore.flexible);
    expect(
      (await kit.planner.openCycle(previous.id)).flexible,
      previousBefore.flexible + 2000,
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
      amount: 300,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    kit.store.currentMemberId = 'amina';
    final north = await kit.expenses.history(actor: kit.amina);
    expect(north.expenses.map((item) => item.title), isNot(contains('Khan tea')));
    expect(
      kit.store.ledgerFor('household-demo').actualExpenses
          .any((item) => item.title == 'Khan tea'),
      isFalse,
    );
    expect(
      kit.store.ledgerFor('household-khan').actualExpenses.single.title,
      'Khan tea',
    );
  });
}

typedef _Kit = ({
  MockHouseholdStore store,
  MockActualExpenseRepository expenses,
  MockSalaryPlannerRepository planner,
  AppSession amina,
});

_Kit _kit() {
  final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
  store.currentMemberId = 'amina';
  return (
    store: store,
    expenses: MockActualExpenseRepository(store),
    planner: MockSalaryPlannerRepository(store),
    amina: AppSession(member: store.findMember('amina')!),
  );
}

void _hold(
  MockHouseholdStore store, {
  required String cycleId,
  required String id,
  required double amount,
}) {
  store.requests.add(
    PurchaseRequest(
      id: 'req-$id',
      householdId: store.activeProfile.id,
      requesterId: 'amina',
      requesterName: 'Amina',
      productName: 'Lamp',
      category: ExpenseCategory.household,
      estimatedPrice: amount,
      priority: RequestPriority.normal,
      status: RequestStatus.approved,
      note: '',
      neededBy: DateTime(2026, 12, 20),
      createdAt: DateTime(2026, 12, 8),
      fromSmartScan: false,
    ),
  );
  store.allocations.add(
    AllocationHold(
      id: id,
      requestId: 'req-$id',
      cycleId: cycleId,
      estimatedAmount: amount,
      createdAt: DateTime(2026, 12, 8),
    ),
  );
}

Future<ActualExpense> _pay(
  _Kit kit, {
  required int amount,
  String? allocationId,
  String? scheduledId,
  DateTime? date,
}) {
  return kit.expenses.create(
    actor: kit.amina,
    title: scheduledId == null ? 'Lamp' : 'Internet bill',
    amount: amount,
    category: scheduledId == null
        ? ExpenseCategory.household
        : ExpenseCategory.utilities,
    expenseDate: date ?? DateTime(2026, 12, 8),
    paymentMethod: scheduledId == null
        ? ExpensePaymentMethod.cash
        : ExpensePaymentMethod.bank,
    currencyCode: 'PKR',
    linkedAllocationId: allocationId,
    linkedScheduledPurchaseId: scheduledId,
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
