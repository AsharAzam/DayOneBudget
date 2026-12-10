import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/approvals/data/approvals_repository.dart';
import 'package:day_one_budget/features/approvals/domain/approval_action.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/salary_planner/data/actual_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/salary_planner/presentation/add_expense_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('actual expenses stay in their household and salary cycle', () async {
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final expenses = MockActualExpenseRepository(store);
    final planner = MockSalaryPlannerRepository(store);
    final amina = AppSession(member: store.findMember('amina')!);
    store.members.add(
      HouseholdMember(
        id: 'user-khan',
        name: 'Sana Khan',
        role: AppRole.earner,
        permissions: FamilyPermissions.earnerAdmin,
        householdId: 'household-khan',
        pinDigest: 'unused',
      ),
    );
    store.createHousehold(
      id: 'household-khan',
      name: 'Khan House',
      country: 'Pakistan',
      currencyCode: 'PKR',
      founderId: 'user-khan',
      founderName: 'Sana Khan',
    );
    store.profileFor('household-khan').salaryAmount = 120000;
    store.profileFor('household-khan').salaryDay = 7;
    final khan = AppSession(member: store.findMember('user-khan')!);

    await expectError<ValidationException>(
      expenses.create(
        actor: amina,
        title: 'Tea',
        amount: 0,
        category: ExpenseCategory.groceries,
        expenseDate: DateTime(2026, 12, 8),
        paymentMethod: ExpensePaymentMethod.cash,
        currencyCode: 'PKR',
      ),
    );
    await expectError<ValidationException>(
      expenses.create(
        actor: amina,
        title: 'Tea',
        amount: -20,
        category: ExpenseCategory.groceries,
        expenseDate: DateTime(2026, 12, 8),
        paymentMethod: ExpensePaymentMethod.cash,
        currencyCode: 'PKR',
      ),
    );

    store.currentMemberId = 'amina';
    final milk = await expenses.create(
      actor: amina,
      title: 'North milk',
      amount: 250,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    final rice = await expenses.create(
      actor: amina,
      title: 'North rice',
      amount: 1000,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 9),
      paymentMethod: ExpensePaymentMethod.bank,
      currencyCode: 'PKR',
    );
    await expenses.create(
      actor: amina,
      title: 'North rent top-up',
      amount: 500,
      category: ExpenseCategory.rent,
      expenseDate: DateTime(2026, 12, 10),
      paymentMethod: ExpensePaymentMethod.card,
      currencyCode: 'PKR',
    );
    final past = await expenses.create(
      actor: amina,
      title: 'November oil',
      amount: 700,
      category: ExpenseCategory.household,
      expenseDate: DateTime(2026, 11, 10),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );

    expect(milk.householdId, store.household.id);
    expect(milk.createdByMemberId, 'amina');
    expect(milk.salaryCycleId, '2026-12-07');
    expect(past.salaryCycleId, '2026-11-07');
    expect(store.ledgerFor('household-khan').actualExpenses, isEmpty);

    final december = await expenses.history(actor: amina);
    expect(december.total, 1750);
    expect(december.count, 3);
    expect(december.byCategory[ExpenseCategory.groceries], 1250);
    expect(december.byCategory[ExpenseCategory.rent], 500);
    expect(december.expenses.map((item) => item.title),
        isNot(contains('November oil')));

    final november = await expenses.history(
      actor: amina,
      cycleId: '2026-11-07',
    );
    expect(november.expenses.single.title, 'November oil');
    expect(november.expenses.single.salaryCycleId, '2026-11-07');

    final edited = await expenses.update(
      actor: amina,
      expenseId: rice.id,
      title: 'North rice',
      amount: 400,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 9),
      paymentMethod: ExpensePaymentMethod.bank,
    );
    expect(edited.salaryCycleId, rice.salaryCycleId);
    expect((await expenses.history(actor: amina)).total, 1150);
    expect(
      (await expenses.history(actor: amina))
          .byCategory[ExpenseCategory.groceries],
      650,
    );

    await expenses.delete(actor: amina, expenseId: milk.id);
    expect((await expenses.history(actor: amina)).total, 900);
    expect(store.templates.firstWhere((item) => item.id == 'rent').defaultAmount,
        80000);

    store.currentMemberId = 'user-khan';
    final khanExpense = await expenses.create(
      actor: khan,
      title: 'Khan tea',
      amount: 180,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    expect(khanExpense.salaryCycleId, '2026-12-07');
    expect(khanExpense.householdId, 'household-khan');
    final khanHistory = await expenses.history(actor: khan);
    expect(khanHistory.expenses.map((item) => item.title), ['Khan tea']);
    expect(khanHistory.total, 180);
    await expectError<ValidationException>(
      expenses.get(actor: khan, expenseId: rice.id),
    );

    store.currentMemberId = 'amina';
    final northAgain = await expenses.history(actor: amina);
    expect(northAgain.expenses.map((item) => item.title),
        isNot(contains('Khan tea')));
    expect(northAgain.total, 900);
    expect(
      store.ledgerFor(store.household.id).actualExpenses.map((item) => item.id),
      isNot(contains(khanExpense.id)),
    );

    final before = await planner.openCycle(null);
    await expenses.create(
      actor: amina,
      title: 'Market fruit',
      amount: 2000,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    final after = await planner.openCycle(null);
    expect(after.actualSpent, before.actualSpent + 2000);
    expect(after.flexible, before.flexible - 2000);
    expect(after.fixedExpenses, before.fixedExpenses);
    expect(after.approvedAllocated, before.approvedAllocated);
  });

  test('linked spending does not deduct a commitment twice', () async {
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final expenses = MockActualExpenseRepository(store);
    final planner = MockSalaryPlannerRepository(store);
    final approvals = MockApprovalsRepository(store);
    final amina = AppSession(member: store.findMember('amina')!);
    store.currentMemberId = 'amina';

    final plan = await planner.currentPlan();
    final rent = plan.expenses.singleWhere((item) => item.name == 'Rent');
    final reserved = await planner.openCycle(null);
    await expenses.create(
      actor: amina,
      title: 'Rent paid',
      amount: 80000,
      category: ExpenseCategory.rent,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.bank,
      currencyCode: 'PKR',
      linkedRecurringExpenseId: rent.id,
    );
    final paid = await planner.openCycle(null);
    expect(paid.actualSpent, 80000);
    expect(paid.flexible, reserved.flexible);
    expect(paid.fixedExpenses, reserved.fixedExpenses);
    expect(store.templates.firstWhere((item) => item.id == 'rent').defaultAmount,
        80000);

    await approvals.decide(
      actor: amina,
      requestId: 'req-shoes',
      action: ApprovalAction.approve,
      note: '',
    );
    final hold = store.allocations.singleWhere((item) => item.requestId == 'req-shoes');
    final allocated = await planner.openCycle(null);
    final linked = await expenses.create(
      actor: amina,
      title: 'School shoes',
      amount: 4500,
      category: ExpenseCategory.education,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
      linkedAllocationId: hold.id,
      linkedRequestId: 'req-shoes',
    );
    final matched = await planner.openCycle(null);
    expect(matched.approvedAllocated, allocated.approvedAllocated);
    expect(matched.flexible, allocated.flexible);
    expect(matched.actualSpent, allocated.actualSpent + 4500);
    expect(hold.estimatedAmount, 4500);

    await expenses.update(
      actor: amina,
      expenseId: linked.id,
      title: 'School shoes',
      amount: 5000,
      category: ExpenseCategory.education,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
    );
    final over = await planner.openCycle(null);
    expect(over.flexible, allocated.flexible - 500);
    expect(over.approvedAllocated, allocated.approvedAllocated);
    expect(store.allocations.single.estimatedAmount, 4500);

    await expenses.update(
      actor: amina,
      expenseId: linked.id,
      title: 'School shoes',
      amount: 3000,
      category: ExpenseCategory.education,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
    );
    final under = await planner.openCycle(null);
    expect(under.flexible, allocated.flexible + 1500);
    expect(under.approvedAllocated, 4500);
    expect(under.actualSpent, 80000 + 3000);
    expect(store.allocations.single.estimatedAmount, 4500);
  });

  testWidgets('the add expense form does not save an invalid expense',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        mockStoreProvider.overrideWithValue(store),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: AddExpenseScreen()),
      ),
    );
    await tester.ensureVisible(find.byKey(AddExpenseScreen.saveKey));
    await tester.tap(find.byKey(AddExpenseScreen.saveKey));
    await tester.pump();
    expect(find.text('Enter an expense title.'), findsOneWidget);
    expect(store.actualExpenses, isEmpty);

    await tester.enterText(find.byKey(AddExpenseScreen.titleKey), 'Milk');
    await tester.enterText(find.byKey(AddExpenseScreen.amountKey), '0');
    await tester.ensureVisible(find.byKey(AddExpenseScreen.saveKey));
    await tester.tap(find.byKey(AddExpenseScreen.saveKey));
    await tester.pump();
    expect(find.text('Enter an amount greater than zero.'), findsOneWidget);
    expect(store.actualExpenses, isEmpty);
  });
}

Future<void> expectError<T extends Object>(Future<Object?> future) async {
  try {
    await future;
    fail('expected $T');
  } on T {
    return;
  }
}
