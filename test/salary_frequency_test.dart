import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/salary_planner/data/independent_salary_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_settings_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/salary_planner/presentation/earner_cycles_screen.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const calculator = EarnerCycleCalculator();

  test('weekly and biweekly cycles are exclusive and do not overlap', () {
    final weekly = calculator.anchored(
      householdId: 'house',
      earnerId: 'earner',
      anchor: DateTime(2026, 12, 1),
      length: 7,
      date: DateTime(2026, 12, 7),
      currencyCode: 'PKR',
      frequency: SalaryFrequency.weekly,
    );
    expect(weekly.start, DateTime(2026, 12, 1));
    expect(weekly.end, DateTime(2026, 12, 8));
    expect(weekly.contains(DateTime(2026, 12, 8)), isFalse);
    final nextWeek = calculator.anchored(
      householdId: 'house',
      earnerId: 'earner',
      anchor: DateTime(2026, 12, 1),
      length: 7,
      date: DateTime(2026, 12, 8),
      currencyCode: 'PKR',
      frequency: SalaryFrequency.weekly,
    );
    expect(nextWeek.start, weekly.end);
    expect(nextWeek.end, DateTime(2026, 12, 15));
    expect(nextWeek.id, contains(':weekly:'));

    final biweekly = calculator.anchored(
      householdId: 'house',
      earnerId: 'earner',
      anchor: DateTime(2026, 12, 1),
      length: 14,
      date: DateTime(2026, 12, 14),
      currencyCode: 'PKR',
      frequency: SalaryFrequency.biweekly,
    );
    expect(biweekly.start, DateTime(2026, 12, 1));
    expect(biweekly.end, DateTime(2026, 12, 15));
    final nextFortnight = calculator.anchored(
      householdId: 'house',
      earnerId: 'earner',
      anchor: DateTime(2026, 12, 1),
      length: 14,
      date: DateTime(2026, 12, 15),
      currencyCode: 'PKR',
      frequency: SalaryFrequency.biweekly,
    );
    expect(nextFortnight.start, DateTime(2026, 12, 15));
    expect(nextFortnight.end, DateTime(2026, 12, 29));

    final leap = calculator.monthly(
      householdId: 'house',
      earnerId: 'earner',
      salaryDay: 31,
      date: DateTime(2024, 2, 15),
      currencyCode: 'PKR',
    );
    expect(leap.start, DateTime(2024, 1, 31));
    expect(leap.end, DateTime(2024, 2, 29));
    expect(leap.id.contains(':weekly:'), isFalse);
    expect(leap.id.contains(':biweekly:'), isFalse);
  });

  test('a frozen monthly cycle stays monthly when later cycles become weekly', () async {
    final kit = await _kit();
    final open = await kit.salary.openCurrent(actor: kit.amina, earnerId: 'amina');
    await kit.salary.scheduleSalaryChange(
      actor: kit.amina,
      memberId: 'amina',
      amount: 50000,
      salaryDay: 7,
      frequency: SalaryFrequency.weekly,
      anchorDate: DateTime(2027, 1, 7),
      effectiveFrom: DateTime(2027, 1, 7),
    );
    final again = await kit.salary.cycleOn(
      actor: kit.amina,
      earnerId: 'amina',
      date: DateTime(2026, 12, 8),
    );
    expect(again.id, open.id);
    expect(again.start, DateTime(2026, 12, 7));
    expect(again.end, DateTime(2027, 1, 7));
    expect(again.frequency, SalaryFrequency.monthly);
    expect(again.expectedSalary, 250000);
    expect(again.id.contains(':weekly:'), isFalse);

    final next = await kit.salary.cycleOn(
      actor: kit.amina,
      earnerId: 'amina',
      date: DateTime(2027, 1, 10),
    );
    expect(next.start, DateTime(2027, 1, 7));
    expect(next.end, DateTime(2027, 1, 14));
    expect(next.frequency, SalaryFrequency.weekly);
    expect(next.expectedSalary, 50000);
    expect(next.id, contains(':weekly:2027-01-07'));
    expect(
      kit.store.activeLedger.earnerCycles[open.id]!.frequency,
      SalaryFrequency.monthly,
    );
    expect(kit.store.household.salaryDay, 7);

    final past = await kit.salary.cycleOn(
      actor: kit.amina,
      earnerId: 'amina',
      date: DateTime(2024, 6, 10),
    );
    expect(past.start, DateTime(2024, 6, 7));
    expect(past.frequency, SalaryFrequency.monthly);
    expect(past.expectedSalary, isNull);
  });

  test('weekly payments can be partial or late without being counted twice', () async {
    final kit = await _kit();
    await kit.salary.scheduleSalaryChange(
      actor: kit.amina,
      memberId: 'amina',
      amount: 10000,
      salaryDay: 7,
      frequency: SalaryFrequency.weekly,
      anchorDate: DateTime(2026, 12, 1),
      effectiveFrom: DateTime(2026, 12, 1),
    );
    final current = await kit.salary.cycleOn(
      actor: kit.amina,
      earnerId: 'amina',
      date: DateTime(2026, 12, 9),
    );
    final previous = await kit.salary.cycleOn(
      actor: kit.amina,
      earnerId: 'amina',
      date: current.start.subtract(const Duration(days: 1)),
    );
    final upcoming = await kit.salary.cycleOn(
      actor: kit.amina,
      earnerId: 'amina',
      date: current.end,
    );
    expect(current.start, DateTime(2026, 12, 8));
    expect(current.end, DateTime(2026, 12, 15));
    expect(previous.start, DateTime(2026, 12, 1));
    expect(previous.end, DateTime(2026, 12, 8));
    expect(upcoming.start, DateTime(2026, 12, 15));
    expect(upcoming.end, DateTime(2026, 12, 22));
    expect(kit.store.activeLedger.earnerCycles, isEmpty);

    final partial = await kit.salary.recordPayment(
      actor: kit.amina,
      earnerId: 'amina',
      amount: 4000,
      receivedDate: DateTime(2026, 12, 9),
    );
    final rest = await kit.salary.recordPayment(
      actor: kit.amina,
      earnerId: 'amina',
      amount: 3000,
      receivedDate: DateTime(2026, 12, 10),
    );
    expect(partial.earnerCycleId, rest.earnerCycleId);
    expect(partial.earnerCycleId, contains(':weekly:2026-12-08'));
    final saved = kit.store.activeLedger.earnerCycles[partial.earnerCycleId]!;
    expect(saved.expectedSalary, 10000);
    expect(saved.pending(7000), 3000);
    expect(saved.frequency, SalaryFrequency.weekly);

    final late = await kit.salary.recordPayment(
      actor: kit.amina,
      earnerId: 'amina',
      amount: 1500,
      receivedDate: DateTime(2026, 12, 3),
    );
    expect(late.earnerCycleId, contains(':weekly:2026-12-01'));
    expect(late.earnerCycleId, isNot(partial.earnerCycleId));

    final december = await kit.salary.cashFlow(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(december.salaryIn, 8500);
    final earlyWeek = await kit.salary.cashFlow(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 7),
    );
    expect(earlyWeek.salaryIn, 1500);
    expect(kit.store.activeLedger.salaryPayments, hasLength(3));
  });

  test('a biweekly cycle keeps every payment on that cycle', () async {
    final kit = await _kit();
    await kit.settings.addEarnerSalary(
      actor: kit.amina,
      memberId: 'omar',
      amount: 40000,
      salaryDay: 20,
    );
    await kit.salary.scheduleSalaryChange(
      actor: kit.amina,
      memberId: 'omar',
      amount: 8000,
      salaryDay: 20,
      frequency: SalaryFrequency.biweekly,
      anchorDate: DateTime(2026, 12, 1),
      effectiveFrom: DateTime(2026, 12, 1),
    );
    final first = await kit.salary.recordPayment(
      actor: kit.amina,
      earnerId: 'omar',
      amount: 2000,
      receivedDate: DateTime(2026, 12, 2),
    );
    final second = await kit.salary.recordPayment(
      actor: kit.amina,
      earnerId: 'omar',
      amount: 5000,
      receivedDate: DateTime(2026, 12, 10),
    );
    expect(first.earnerCycleId, second.earnerCycleId);
    expect(first.earnerCycleId, contains(':biweekly:2026-12-01'));
    final cycle = await kit.salary.cycleOn(
      actor: kit.amina,
      earnerId: 'omar',
      date: DateTime(2026, 12, 14),
    );
    expect(cycle.start, DateTime(2026, 12, 1));
    expect(cycle.end, DateTime(2026, 12, 15));
    expect(cycle.pending(7000), 1000);
    final flow = await kit.salary.cashFlow(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(flow.salaryIn, 7000);
  });

  testWidgets('refreshing salary cycles does not create a weekly cycle', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kit = await _kit();
    await kit.salary.scheduleSalaryChange(
      actor: kit.amina,
      memberId: 'amina',
      amount: 10000,
      salaryDay: 7,
      frequency: SalaryFrequency.weekly,
      anchorDate: DateTime(2026, 12, 1),
      effectiveFrom: DateTime(2026, 12, 1),
    );
    await tester.pumpWidget(UncontrolledProviderScope(
      container: kit.container,
      child: const MaterialApp(home: EarnerCyclesScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('1 Dec 2026 to 8 Dec 2026'), findsOneWidget);
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
    await tester.tap(find.byKey(const Key('salary-cycles-refresh')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('cycle-next')));
    await tester.pump();
    expect(find.textContaining('8 Dec 2026 to 15 Dec 2026'), findsOneWidget);
    await tester.tap(find.byKey(const Key('cycle-next')));
    await tester.pump();
    expect(find.textContaining('15 Dec 2026 to 22 Dec 2026'), findsOneWidget);
    expect(find.text('Weekly'), findsWidgets);
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
  });

  test('recurring expenses follow daily, weekly, biweekly, and monthly dates', () async {
    final kit = await _kit();
    kit.store.activeLedger.templates.add(RecurringExpenseTemplate(
      id: 'weekly-market',
      name: 'Market',
      defaultAmount: 2000,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.weekly,
      anchorDate: DateTime(2026, 12, 1),
    ));
    kit.store.activeLedger.templates.add(RecurringExpenseTemplate(
      id: 'biweekly-fuel',
      name: 'Fuel',
      defaultAmount: 3000,
      category: ExpenseCategory.transport,
      frequency: RecurrenceFrequency.biweekly,
      anchorDate: DateTime(2026, 12, 1),
    ));
    kit.store.activeLedger.templates.add(RecurringExpenseTemplate(
      id: 'daily-milk',
      name: 'Milk',
      defaultAmount: 200,
      category: ExpenseCategory.groceries,
      frequency: RecurrenceFrequency.daily,
      anchorDate: DateTime(2026, 12, 1),
    ));
    final first = await kit.salary.ensureOccurrences(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    final second = await kit.salary.ensureOccurrences(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(first.where((item) => item.templateId == 'rent'), hasLength(1));
    expect(second.where((item) => item.templateId == 'rent'), hasLength(1));
    expect(first.where((item) => item.templateId == 'weekly-market'), hasLength(5));
    expect(
      kit.store.activeLedger.recurringOccurrences
          .where((item) => item.templateId == 'weekly-market'),
      hasLength(5),
    );
    expect(first.where((item) => item.templateId == 'biweekly-fuel'), hasLength(3));
    expect(
      first.where((item) => item.templateId == 'daily-milk'),
      hasLength(31),
    );
    expect(
      first.map((item) => item.id).toSet(),
      hasLength(first.length),
    );
    expect(first.every((item) => item.preferredEarnerId == null), isTrue);

    kit.store.members.add(HouseholdMember(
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
    final khan = AppSession(member: kit.store.findMember('user-khan')!);
    kit.store.currentMemberId = 'user-khan';
    final khanFlow = await kit.salary.cashFlow(
      actor: khan,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(khanFlow.salaryIn, 0);
    expect(khanFlow.unpaidCommitments, 0);
    expect(kit.store.ledgerFor('household-demo').recurringOccurrences, isNotEmpty);
    expect(kit.store.ledgerFor('household-khan').recurringOccurrences, isEmpty);
  });
}

typedef _Kit = ({
  MockHouseholdStore store,
  ProviderContainer container,
  MockIndependentSalaryRepository salary,
  MockSalarySettingsRepository settings,
  AppSession amina,
});

Future<_Kit> _kit() async {
  final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
  store.currentMemberId = 'amina';
  final container = ProviderContainer(overrides: [
    tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
    mockStoreProvider.overrideWithValue(store),
  ]);
  addTearDown(container.dispose);
  await container.read(sessionControllerProvider.notifier).signIn(
        'amina',
        pin: MockAccess.aminaPin,
      );
  return (
    store: store,
    container: container,
    salary: MockIndependentSalaryRepository(store),
    settings: MockSalarySettingsRepository(store),
    amina: AppSession(member: store.findMember('amina')!),
  );
}
