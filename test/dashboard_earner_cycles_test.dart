import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/home/presentation/home_controller.dart';
import 'package:day_one_budget/features/home/presentation/home_screen.dart';
import 'package:day_one_budget/features/salary_planner/data/actual_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/independent_salary_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_settings_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_planner_screen.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('the dashboard uses household cash flow and separate earner cycles', () async {
    final kit = await _kit();
    await kit.settings.addEarnerSalary(
      actor: kit.amina,
      memberId: 'omar',
      amount: 40000,
      salaryDay: 20,
    );
    await kit.salary.recordPayment(
      actor: kit.amina,
      earnerId: 'amina',
      amount: 100000,
      receivedDate: DateTime(2026, 12, 8),
    );
    await kit.salary.recordPayment(
      actor: kit.amina,
      earnerId: 'amina',
      amount: 50000,
      receivedDate: DateTime(2026, 12, 9),
    );
    await kit.salary.recordOtherIncome(
      actor: kit.amina,
      kind: OtherIncomeKind.freelance,
      amount: 4000,
      receivedDate: DateTime(2026, 12, 9),
      status: OtherIncomeStatus.expected,
    );
    await kit.salary.recordOtherIncome(
      actor: kit.amina,
      kind: OtherIncomeKind.rental,
      amount: 3000,
      receivedDate: DateTime(2026, 12, 10),
      status: OtherIncomeStatus.received,
    );
    await kit.expenses.create(
      actor: kit.amina,
      title: 'Market',
      amount: 2000,
      category: ExpenseCategory.groceries,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
    );
    final beforeCycles = kit.store.activeLedger.earnerCycles.length;
    final home = await kit.container.read(homeControllerProvider.future);
    final flow = home.cashFlow!;
    expect(flow.salaryIn, 150000);
    expect(flow.otherIncomeIn, 3000);
    expect(flow.confirmedIncome, 153000);
    expect(flow.actualOut, 2000);
    expect(flow.openingConfigured, isFalse);
    expect(flow.availableAfterReservations, isNull);
    expect(home.earners.map((item) => item.memberId), containsAll(['amina', 'omar']));
    final amina = home.earners.singleWhere((item) => item.memberId == 'amina');
    final omar = home.earners.singleWhere((item) => item.memberId == 'omar');
    expect(amina.cycle.start, DateTime(2026, 12, 7));
    expect(amina.cycle.end, DateTime(2027, 1, 7));
    expect(omar.cycle.start, DateTime(2026, 11, 20));
    expect(omar.cycle.end, DateTime(2026, 12, 20));
    expect(amina.received, 150000);
    expect(amina.pending, 100000);
    expect(omar.received, 0);
    expect(home.activity.where((item) => item.kind == 'Other income'), hasLength(1));
    expect(kit.store.activeLedger.earnerCycles.length, beforeCycles);

    await kit.salary.setOpeningBalance(actor: kit.amina, amount: 0);
    kit.container.invalidate(homeControllerProvider);
    final zero = (await kit.container.read(homeControllerProvider.future)).cashFlow!;
    expect(zero.openingConfigured, isTrue);
    expect(zero.openingBalance, 0);
    expect(
      zero.availableAfterReservations,
      0 + zero.confirmedIncome - zero.actualOut - zero.savingsOut -
          zero.outstandingReservations - zero.unpaidCommitments,
    );

    final cyclesAfter = kit.store.activeLedger.earnerCycles.length;
    final occurrences = kit.store.activeLedger.recurringOccurrences.length;
    kit.container.invalidate(homeControllerProvider);
    await kit.container.read(homeControllerProvider.future);
    expect(kit.store.activeLedger.earnerCycles.length, cyclesAfter);
    expect(kit.store.activeLedger.recurringOccurrences.length, occurrences);
  });

  test('opening the dashboard does not freeze a cycle or duplicate occurrences', () async {
    final kit = await _kit();
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
    await kit.container.read(homeControllerProvider.future);
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
    final created = kit.store.activeLedger.recurringOccurrences.length;
    kit.container.invalidate(homeControllerProvider);
    await kit.container.read(homeControllerProvider.future);
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
    expect(kit.store.activeLedger.recurringOccurrences.length, created);
    expect(
      kit.store.activeLedger.recurringOccurrences
          .where((item) => item.templateId == 'rent'),
      hasLength(1),
    );
  });

  test('a frozen earner cycle stays put when the dashboard is refreshed', () async {
    final kit = await _kit();
    final frozen = await kit.salary.openCurrent(actor: kit.amina, earnerId: 'amina');
    await kit.salary.scheduleSalaryChange(
      actor: kit.amina,
      memberId: 'amina',
      amount: 180000,
      salaryDay: 7,
      effectiveFrom: DateTime(2026, 12, 8),
    );
    final home = await kit.container.read(homeControllerProvider.future);
    expect(
      home.earners.single.cycle.expectedSalary,
      frozen.expectedSalary,
    );
    expect(home.earners.single.cycle.start, frozen.start);
  });

  test('household dashboards stay isolated and reject unauthorized writes', () async {
    final kit = await _kit();
    await kit.salary.recordPayment(
      actor: kit.amina,
      earnerId: 'amina',
      amount: 10000,
      receivedDate: DateTime(2026, 12, 8),
    );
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
    final khanHome = await kit.salary.cashFlow(
      actor: khan,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(khanHome.salaryIn, 0);
    expect(kit.store.ledgerFor('household-demo').salaryPayments, hasLength(1));

    final hira = AppSession(member: kit.store.findMember('hira')!);
    kit.store.currentMemberId = 'amina';
    await _expectError<PermissionDeniedException>(
      kit.salary.cashFlow(
        actor: hira,
        from: DateTime(2026, 12, 1),
        to: DateTime(2026, 12, 31),
      ),
    );
    await _expectError<PermissionDeniedException>(
      kit.salary.recordPayment(
        actor: hira,
        earnerId: 'amina',
        amount: 1000,
        receivedDate: DateTime(2026, 12, 8),
      ),
    );
    await _expectError<PermissionDeniedException>(
      kit.salary.setOpeningBalance(actor: hira, amount: 0),
    );
  });

  test('an empty household does not invent salary or an opening balance', () async {
    final kit = await _kit();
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
    final flow = await kit.salary.cashFlow(
      actor: khan,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(flow.openingBalance, isNull);
    expect(flow.salaryIn, 0);
    expect(flow.confirmedIncome, 0);
    expect(kit.store.profileFor('household-khan').salaryAmount, 0);
  });

  testWidgets('the dashboard shows earner cards and hides forbidden actions', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 2800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kit = await _kit();
    await kit.settings.addEarnerSalary(
      actor: kit.amina,
      memberId: 'omar',
      amount: 40000,
      salaryDay: 20,
    );
    await tester.pumpWidget(UncontrolledProviderScope(
      container: kit.container,
      child: const MaterialApp(home: HomeScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.scrollUntilVisible(
      find.byKey(const Key('earner-card-omar')),
      300,
    );
    expect(find.byKey(const Key('earner-card-amina')), findsOneWidget);
    expect(find.byKey(const Key('earner-card-omar')), findsOneWidget);
    expect(find.textContaining('7 Dec 2026 – 7 Jan 2027'), findsWidgets);
    expect(find.textContaining('20 Nov 2026 – 20 Dec 2026'), findsOneWidget);
    expect(find.byKey(const Key('household-available')), findsOneWidget);
    expect(find.text('Opening balance is not configured.'), findsOneWidget);
    expect(find.byKey(const Key('action-add-salary')), findsOneWidget);
    expect(find.byKey(const Key('action-add-income')), findsOneWidget);
    expect(kit.store.activeLedger.earnerCycles, isEmpty);

    await kit.container.read(sessionControllerProvider.notifier).signIn(
          'hira',
          pin: MockAccess.hiraPin,
        );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Hira Qureshi'), findsOneWidget);
    expect(find.byKey(const Key('action-add-salary')), findsNothing);
    expect(find.byKey(const Key('household-overview')), findsNothing);
    expect(find.byKey(const Key('action-open-reports')), findsNothing);
  });

  testWidgets('the planner switches earners without writing a cycle', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 4200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final kit = await _kit();
    await kit.settings.addEarnerSalary(
      actor: kit.amina,
      memberId: 'omar',
      amount: 40000,
      salaryDay: 20,
    );
    await tester.pumpWidget(UncontrolledProviderScope(
      container: kit.container,
      child: const MaterialApp(home: SalaryPlannerScreen()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.ensureVisible(find.byKey(const Key('earner-cycle-section')));
    await tester.tap(find.byKey(const Key('earner-cycle-section')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.ensureVisible(find.byKey(const Key('planner-earner-omar')));
    await tester.tap(find.byKey(const Key('planner-earner-omar')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('20 Nov 2026 – 20 Dec 2026'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('planner-earner-amina')));
    await tester.tap(find.byKey(const Key('planner-earner-amina')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('7 Dec 2026 – 7 Jan 2027'), findsOneWidget);
    expect(kit.store.activeLedger.earnerCycles, isEmpty);
  });
}

typedef _Kit = ({
  MockHouseholdStore store,
  ProviderContainer container,
  MockIndependentSalaryRepository salary,
  MockSalarySettingsRepository settings,
  MockActualExpenseRepository expenses,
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
    expenses: MockActualExpenseRepository(store),
    amina: AppSession(member: store.findMember('amina')!),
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
