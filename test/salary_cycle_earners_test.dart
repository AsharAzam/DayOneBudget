import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_settings_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const calculator = SalaryCycleCalculator();

  test('a cycle snapshot stays after the recurring template changes', () async {
    final kit = _kit();
    final plan = await kit.planner.currentPlan();
    final rent = plan.expenses.singleWhere((item) => item.templateId == 'rent');
    expect(rent.amount, 80000);
    final snapshot = kit.store.activeLedger.recurringSnapshots[plan.cycle.id]!;
    expect(snapshot.singleWhere((item) => item.templateId == 'rent').amount, 80000);
    expect(snapshot.singleWhere((item) => item.templateId == 'rent').name, 'Rent');

    kit.store.replaceTemplate(RecurringExpenseTemplate(
      id: 'rent',
      name: 'Rent revised',
      defaultAmount: 99000,
      category: ExpenseCategory.rent,
    ));
    final again = await kit.planner.currentPlan();
    expect(
      again.expenses.singleWhere((item) => item.templateId == 'rent').amount,
      80000,
    );
    expect(
      again.expenses.singleWhere((item) => item.templateId == 'rent').name,
      'Rent',
    );
    expect(
      kit.store.activeLedger.recurringSnapshots[plan.cycle.id]!
          .singleWhere((item) => item.templateId == 'rent')
          .amount,
      80000,
    );
    expect(
      kit.store.templates.singleWhere((item) => item.id == 'rent').defaultAmount,
      99000,
    );
  });

  test('update future recurring amount changes only later cycles', () async {
    final kit = _kit();
    final current = await kit.planner.currentPlan();
    final rent = current.expenses.singleWhere((item) => item.templateId == 'rent');
    await kit.planner.updateExpense(
      actor: kit.amina,
      expenseId: rent.id,
      amount: 90000,
      updateFutureAmount: true,
    );
    expect(
      kit.store.templates.singleWhere((item) => item.id == 'rent').defaultAmount,
      90000,
    );
    expect(
      kit.store.cycleExpenses
          .singleWhere((item) => item.id == rent.id)
          .amount,
      90000,
    );
    expect(
      kit.store.activeLedger.recurringSnapshots[current.cycle.id]!
          .singleWhere((item) => item.templateId == 'rent')
          .amount,
      80000,
    );

    final opened = await kit.planner.openCycle(null);
    final future = opened.timeline.last;
    final preview = await kit.planner.openCycle(future.id);
    expect(preview.isPreview, isTrue);
    expect(
      preview.expenses.singleWhere((item) => item.templateId == 'rent').amount,
      90000,
    );
    expect(
      opened.expenses.singleWhere((item) => item.templateId == 'school').amount,
      25000,
    );
  });

  test('editing the open cycle leaves future cycles on the old default', () async {
    final kit = _kit();
    final current = await kit.planner.currentPlan();
    final rent = current.expenses.singleWhere((item) => item.templateId == 'rent');
    await kit.planner.updateExpense(
      actor: kit.amina,
      expenseId: rent.id,
      amount: 81000,
      updateFutureAmount: false,
    );
    expect(
      kit.store.templates.singleWhere((item) => item.id == 'rent').defaultAmount,
      80000,
    );
    final opened = await kit.planner.openCycle(null);
    final preview = await kit.planner.openCycle(opened.timeline.last.id);
    expect(
      preview.expenses.singleWhere((item) => item.templateId == 'rent').amount,
      80000,
    );
    expect(
      (await kit.planner.currentPlan())
          .expenses
          .singleWhere((item) => item.templateId == 'rent')
          .amount,
      81000,
    );
  });

  test('a past salary cycle stays immutable', () async {
    final kit = _kit();
    final opened = await kit.planner.openCycle(null);
    final past = opened.timeline.singleWhere((cycle) => cycle.end == opened.cycle.start);
    final pastBudget = await kit.planner.openCycle(past.id);
    final pastRent = pastBudget.expenses.singleWhere((item) => item.templateId == 'rent');
    final frozenIncome = kit.store.recordedCycles[past.id]!.income;

    final currentRent = opened.expenses.singleWhere((item) => item.templateId == 'rent');
    await kit.planner.updateExpense(
      actor: kit.amina,
      expenseId: currentRent.id,
      amount: 90000,
      updateFutureAmount: true,
    );
    await kit.settings.saveExpectedSalary(
      householdId: kit.store.household.id,
      memberId: 'amina',
      amount: 180000,
      salaryDay: 7,
      actor: kit.amina,
    );

    final pastAgain = await kit.planner.openCycle(past.id);
    expect(
      pastAgain.expenses.singleWhere((item) => item.templateId == 'rent').amount,
      pastRent.amount,
    );
    expect(pastAgain.expenses.singleWhere((item) => item.templateId == 'rent').name, 'Rent');
    expect(kit.store.recordedCycles[past.id]!.income, frozenIncome);
    await _expectError<ValidationException>(
      kit.planner.updateExpense(
        actor: kit.amina,
        expenseId: pastRent.id,
        amount: 1000,
        updateFutureAmount: false,
      ),
    );
  });

  test('a future preview does not store a cycle or snapshot', () async {
    final kit = _kit();
    final opened = await kit.planner.openCycle(null);
    final future = opened.timeline.last;
    final recorded = kit.store.recordedCycles.keys.toSet();
    final snapshots = kit.store.activeLedger.recurringSnapshots.keys.toSet();
    final expenses = kit.store.cycleExpenses.map((item) => item.cycleId).toSet();
    expect(future.start.isAfter(opened.cycle.start), isTrue);
    expect(recorded.contains(future.id), isFalse);

    final preview = await kit.planner.openCycle(future.id);
    expect(preview.isPreview, isTrue);
    expect(preview.expenses, isNotEmpty);
    expect(kit.store.recordedCycles.keys.toSet(), recorded);
    expect(kit.store.activeLedger.recurringSnapshots.keys.toSet(), snapshots);
    expect(kit.store.cycleExpenses.map((item) => item.cycleId).toSet(), expenses);
    expect(kit.store.recordedCycles.containsKey(future.id), isFalse);
    expect(kit.store.activeLedger.recurringSnapshots.containsKey(future.id), isFalse);
  });

  test('salary day 31 clamps and cycles do not overlap', () {
    final january = calculator.cycleContaining(
      salaryDay: 31,
      income: 1000,
      date: DateTime(2026, 1, 31),
    );
    final february = calculator.cycleContaining(
      salaryDay: 31,
      income: 1000,
      date: january.end,
    );
    final march = calculator.cycleContaining(
      salaryDay: 31,
      income: 1000,
      date: february.end,
    );
    expect(january.id, '2026-01-31');
    expect(january.end, DateTime(2026, 2, 28));
    expect(february.id, '2026-02-28');
    expect(february.start, january.end);
    expect(february.end, DateTime(2026, 3, 31));
    expect(march.id, '2026-03-31');
    expect(march.start, february.end);
    expect(march.end, DateTime(2026, 4, 30));
    expect(january.contains(january.end), isFalse);
    expect(february.contains(february.start), isTrue);
    expect(january.id == february.id, isFalse);
  });

  test('leap-year February uses the 29th and the next cycle starts in March', () {
    final january = calculator.cycleContaining(
      salaryDay: 31,
      income: 1000,
      date: DateTime(2024, 2, 15),
    );
    final february = calculator.cycleContaining(
      salaryDay: 31,
      income: 1000,
      date: DateTime(2024, 2, 29),
    );
    final march = calculator.cycleContaining(
      salaryDay: 31,
      income: 1000,
      date: february.end,
    );
    expect(january.end, DateTime(2024, 2, 29));
    expect(february.id, '2024-02-29');
    expect(february.end, DateTime(2024, 3, 31));
    expect(march.start, february.end);
    expect(february.contains(DateTime(2024, 2, 29)), isTrue);
    expect(february.contains(DateTime(2024, 3, 31)), isFalse);
  });

  test('two earners keep separate salary profiles', () async {
    final kit = _kit();
    await kit.settings.addEarnerSalary(
      actor: kit.amina,
      memberId: 'omar',
      amount: 40000,
      salaryDay: 20,
    );
    await kit.settings.saveExpectedSalary(
      householdId: kit.store.household.id,
      memberId: 'omar',
      amount: 55000,
      salaryDay: 20,
      actor: kit.amina,
    );
    final amina = kit.store.household.earners.singleWhere((item) => item.memberId == 'amina');
    final omar = kit.store.household.earners.singleWhere((item) => item.memberId == 'omar');
    expect(amina.expectedAmount, 250000);
    expect(amina.salaryDay, 7);
    expect(amina.currencyCode, 'PKR');
    expect(omar.expectedAmount, 55000);
    expect(omar.salaryDay, 20);
    expect(omar.memberId, 'omar');
    expect(kit.store.household.salaryDay, 7);
  });

  test('household expected income sums active configured earners', () async {
    final kit = _kit();
    await kit.settings.addEarnerSalary(
      actor: kit.amina,
      memberId: 'omar',
      amount: 40000,
      salaryDay: 20,
    );
    expect(kit.store.household.salaryAmount, 290000);
    final budget = await kit.planner.openCycle(null);
    expect(budget.expectedSalary, 290000);
    expect(
      budget.earners.singleWhere((item) => item.memberId == 'amina').expectedAmount,
      250000,
    );
    expect(
      budget.earners.singleWhere((item) => item.memberId == 'omar').expectedAmount,
      40000,
    );
  });

  test('partial payments from the same earner add up', () async {
    final kit = _kit();
    await kit.settings.addEarnerSalary(
      actor: kit.amina,
      memberId: 'omar',
      amount: 40000,
      salaryDay: 20,
    );
    await kit.planner.confirmSalary(
      actor: kit.amina,
      amount: 100000,
      receivedDate: DateTime(2026, 12, 8),
      earnerMemberId: 'amina',
    );
    await kit.planner.confirmSalary(
      actor: kit.amina,
      amount: 50000,
      receivedDate: DateTime(2026, 12, 9),
      earnerMemberId: 'amina',
    );
    final summary = await kit.planner.confirmSalary(
      actor: kit.amina,
      amount: 40000,
      receivedDate: DateTime(2026, 12, 10),
      earnerMemberId: 'omar',
    );
    expect(summary.totalReceived, 190000);
    expect(summary.pendingAmount, 100000);
    expect(summary.expectedAmount, 290000);
    expect(
      summary.earners.singleWhere((item) => item.memberId == 'amina').receivedAmount,
      150000,
    );
    expect(
      summary.earners.singleWhere((item) => item.memberId == 'omar').receivedAmount,
      40000,
    );
    expect(
      kit.store.salaryPayments.where((item) => item.earnerMemberId == 'amina'),
      hasLength(2),
    );
  });

  test('salary received above expected is not capped', () async {
    final kit = _kit();
    final summary = await kit.planner.confirmSalary(
      actor: kit.amina,
      amount: 300000,
      receivedDate: DateTime(2026, 12, 8),
    );
    expect(summary.expectedAmount, 250000);
    expect(summary.totalReceived, 300000);
    expect(summary.pendingAmount, 0);
    expect(summary.status, SalaryReceiptStatus.aboveExpected);
    final budget = await kit.planner.openCycle(null);
    expect(budget.salaryReceived, 300000);
    expect(budget.salaryPending, 0);
    expect(budget.flexible, 300000 - 172000 - 11500);
  });

  test('an inactive earner is left out of future expected salary', () async {
    final kit = _kit();
    await kit.settings.addEarnerSalary(
      actor: kit.amina,
      memberId: 'omar',
      amount: 40000,
      salaryDay: 20,
    );
    final payment = await kit.planner.confirmSalary(
      actor: kit.amina,
      amount: 40000,
      receivedDate: DateTime(2026, 12, 8),
      earnerMemberId: 'omar',
    );
    expect(payment.payments.single.earnerMemberId, 'omar');
    await kit.settings.setEarnerActive(
      actor: kit.amina,
      memberId: 'omar',
      active: false,
    );
    expect(kit.store.household.salaryAmount, 250000);
    expect(
      kit.store.household.earners.singleWhere((item) => item.memberId == 'omar').active,
      isFalse,
    );
    final budget = await kit.planner.openCycle(null);
    expect(budget.expectedSalary, 250000);
    expect(
      budget.earners.singleWhere((item) => item.memberId == 'omar').expectedAmount,
      0,
    );
    expect(budget.salaryReceived, 40000);
    expect(kit.store.salaryPayments.single.amount, 40000);
    expect(kit.store.salaryPayments.single.earnerMemberId, 'omar');
    expect(kit.store.salaryPayments.single.earnerName, 'Omar Qureshi');
  });

  test('payments stay with the earner who received them', () async {
    final kit = _kit();
    await kit.planner.confirmSalary(
      actor: kit.omar,
      amount: 80000,
      receivedDate: DateTime(2026, 12, 8),
    );
    await kit.planner.confirmSalary(
      actor: kit.amina,
      amount: 20000,
      receivedDate: DateTime(2026, 12, 9),
      earnerMemberId: 'amina',
    );
    await _expectError<ValidationException>(
      kit.planner.confirmSalary(
        actor: kit.amina,
        amount: 1000,
        receivedDate: DateTime(2026, 12, 9),
        earnerMemberId: 'hira',
      ),
    );
    expect(kit.store.salaryPayments, hasLength(2));
    expect(kit.store.salaryPayments.first.earnerMemberId, 'omar');
    expect(kit.store.salaryPayments.last.earnerMemberId, 'amina');
    expect(
      kit.store.household.earners.singleWhere((item) => item.memberId == 'amina').expectedAmount,
      250000,
    );
  });

  test('switching household does not leak salary profiles or payments', () async {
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
    final khanProfile = kit.store.profileFor('household-khan');
    khanProfile.earners.single.expectedAmount = 120000;
    khanProfile.earners.single.salaryDay = 7;
    khanProfile.applyEarnerTotals();
    final khan = AppSession(member: kit.store.findMember('user-khan')!);

    kit.store.currentMemberId = 'user-khan';
    await kit.planner.confirmSalary(
      actor: khan,
      amount: 40000,
      receivedDate: DateTime(2026, 12, 8),
    );
    kit.store.currentMemberId = 'amina';
    await kit.planner.confirmSalary(
      actor: kit.amina,
      amount: 90000,
      receivedDate: DateTime(2026, 12, 8),
    );

    expect(
      kit.store.ledgerFor('household-khan').salaryPayments.single.amount,
      40000,
    );
    expect(
      kit.store.ledgerFor('household-khan').salaryPayments.single.earnerMemberId,
      'user-khan',
    );
    expect(
      kit.store.ledgerFor(kit.store.household.id).salaryPayments.single.amount,
      90000,
    );
    expect(
      kit.store.ledgerFor(kit.store.household.id).salaryPayments.single.earnerMemberId,
      'amina',
    );
    expect(khanProfile.salaryAmount, 120000);
    expect(kit.store.household.salaryAmount, 250000);
    expect(
      kit.store.household.earners.any((item) => item.memberId == 'user-khan'),
      isFalse,
    );
  });
}

typedef _Kit = ({
  MockHouseholdStore store,
  MockSalaryPlannerRepository planner,
  MockSalarySettingsRepository settings,
  AppSession amina,
  AppSession omar,
});

_Kit _kit() {
  final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
  store.currentMemberId = 'amina';
  return (
    store: store,
    planner: MockSalaryPlannerRepository(store),
    settings: MockSalarySettingsRepository(store),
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
