import 'package:day_one_budget/app/theme/app_theme.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/theme_preference_store.dart';
import 'package:day_one_budget/features/approvals/domain/approval_record.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/salary_planner/data/actual_expense_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/independent_salary_repository.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_settings_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/actual_expense.dart';
import 'package:day_one_budget/features/salary_planner/domain/earner_cycle.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:day_one_budget/features/salary_planner/presentation/independent_salary_widgets.dart';
import 'package:day_one_budget/features/salary_planner/presentation/theme_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const calculator = EarnerCycleCalculator();

  test('two earners keep independent salary days and cycle ids', () async {
    final kit = _kit();
    await kit.settings.addEarnerSalary(
      actor: kit.amina,
      memberId: 'omar',
      amount: 40000,
      salaryDay: 20,
    );
    final amina = await kit.salary.openCurrent(actor: kit.amina, earnerId: 'amina');
    final omar = await kit.salary.openCurrent(actor: kit.amina, earnerId: 'omar');
    expect(amina.start, DateTime(2026, 12, 7));
    expect(amina.end, DateTime(2027, 1, 7));
    expect(omar.start, DateTime(2026, 11, 20));
    expect(omar.end, DateTime(2026, 12, 20));
    expect(amina.id, isNot(omar.id));
    expect(amina.id, contains('amina'));
    expect(omar.id, contains('omar'));
    expect(kit.store.household.salaryDay, 7);
  });

  test('the same salary day still produces a distinct cycle for each earner', () async {
    final kit = _kit();
    await kit.settings.addEarnerSalary(
      actor: kit.amina,
      memberId: 'omar',
      amount: 40000,
      salaryDay: 7,
    );
    final amina = await kit.salary.openCurrent(actor: kit.amina, earnerId: 'amina');
    final omar = await kit.salary.openCurrent(actor: kit.amina, earnerId: 'omar');
    expect(amina.start, omar.start);
    expect(amina.id, isNot(omar.id));
  });

  test('salary day 31, leap years, and a long walk have no gaps', () {
    final january = calculator.monthly(
      householdId: 'house',
      earnerId: 'earner',
      salaryDay: 31,
      date: DateTime(2026, 1, 31),
      currencyCode: 'PKR',
    );
    final february = calculator.between(
      householdId: 'house',
      earnerId: 'earner',
      start: january.end,
      end: calculator.nextBoundary(january.end, 31),
      salaryDay: 31,
      currencyCode: 'PKR',
    );
    expect(january.end, DateTime(2026, 2, 28));
    expect(february.start, january.end);
    expect(february.end, DateTime(2026, 3, 31));
    final leap = calculator.monthly(
      householdId: 'house',
      earnerId: 'earner',
      salaryDay: 31,
      date: DateTime(2024, 2, 15),
      currencyCode: 'PKR',
    );
    expect(leap.end, DateTime(2024, 2, 29));
    final walked = calculator.walk(
      householdId: 'house',
      earnerId: 'earner',
      salaryDay: 7,
      from: DateTime(2023, 1, 1),
      until: DateTime(2026, 12, 8),
      currencyCode: 'PKR',
    );
    expect(walked.length, greaterThan(18));
    for (var index = 1; index < walked.length; index++) {
      expect(walked[index].start, walked[index - 1].end);
      expect(walked[index].contains(walked[index].end), isFalse);
    }
  });

  test('a salary day change keeps the open cycle and starts the next one at its end', () async {
    final kit = _kit();
    final open = await kit.salary.openCurrent(actor: kit.amina, earnerId: 'amina');
    await kit.salary.scheduleSalaryChange(
      actor: kit.amina,
      memberId: 'amina',
      amount: 180000,
      salaryDay: 15,
      effectiveFrom: DateTime(2027, 1, 7),
    );
    final again = await kit.salary.cycleOn(
      actor: kit.amina,
      earnerId: 'amina',
      date: DateTime(2026, 12, 8),
    );
    expect(again.start, open.start);
    expect(again.end, open.end);
    expect(again.expectedSalary, 250000);
    expect(kit.store.household.salaryDay, 7);
    final next = await kit.salary.cycleOn(
      actor: kit.amina,
      earnerId: 'amina',
      date: DateTime(2027, 1, 10),
    );
    expect(next.start, DateTime(2027, 1, 7));
    expect(next.end, DateTime(2027, 1, 15));
    expect(next.id, isNot(open.id));
  });

  test('a closed cycle that was never opened does not invent today\'s salary', () async {
    final kit = _kit();
    final past = await kit.salary.cycleOn(
      actor: kit.amina,
      earnerId: 'amina',
      date: DateTime(2024, 6, 10),
    );
    expect(past.expectedSalary, isNull);
    expect(past.status, EarnerCycleStatus.unrecorded);
    expect(past.start, DateTime(2024, 6, 7));
    await kit.salary.scheduleSalaryChange(
      actor: kit.amina,
      memberId: 'amina',
      amount: 90000,
      salaryDay: 7,
      effectiveFrom: DateTime(2026, 12, 8),
    );
    final pastAgain = await kit.salary.cycleOn(
      actor: kit.amina,
      earnerId: 'amina',
      date: DateTime(2024, 6, 10),
    );
    expect(pastAgain.expectedSalary, isNull);
    expect(pastAgain.start, past.start);
    expect(pastAgain.end, past.end);
  });

  test('payments stay on the earner cycle and can be edited or removed', () async {
    final kit = _kit();
    final first = await kit.salary.recordPayment(
      actor: kit.amina,
      earnerId: 'amina',
      amount: 100000,
      receivedDate: DateTime(2026, 12, 8),
      reference: 'slip-1',
    );
    final second = await kit.salary.recordPayment(
      actor: kit.amina,
      earnerId: 'amina',
      amount: 200000,
      receivedDate: DateTime(2026, 12, 20),
    );
    expect(first.earnerMemberId, 'amina');
    expect(first.earnerCycleId, contains('amina:2026-12-07'));
    expect(second.earnerCycleId, first.earnerCycleId);
    final cycle = await kit.salary.openCurrent(actor: kit.amina, earnerId: 'amina');
    expect(cycle.pending(300000), 0);
    expect(300000 > cycle.expectedSalary!, isTrue);
    await _expectError<ValidationException>(kit.salary.recordPayment(
      actor: kit.amina,
      earnerId: 'amina',
      amount: 100000,
      receivedDate: DateTime(2026, 12, 8),
      reference: 'slip-1',
    ));
    await kit.salary.editPayment(
      actor: kit.amina,
      paymentId: first.id,
      amount: 80000,
    );
    expect(kit.store.salaryPayments.singleWhere((item) => item.id == first.id).amount, 80000);
    await kit.salary.deletePayment(actor: kit.amina, paymentId: second.id);
    expect(kit.store.salaryPayments, hasLength(1));
    expect(kit.store.salaryPayments.single.earnerMemberId, 'amina');
    await _expectError<ValidationException>(kit.salary.recordPayment(
      actor: kit.amina,
      earnerId: 'hira',
      amount: 1000,
      receivedDate: DateTime(2026, 12, 8),
    ));
  });

  test('other income is separate from salary and only received cash counts', () async {
    final kit = _kit();
    await kit.salary.recordPayment(
      actor: kit.amina,
      earnerId: 'amina',
      amount: 50000,
      receivedDate: DateTime(2026, 12, 8),
    );
    await kit.salary.recordOtherIncome(
      actor: kit.amina,
      kind: OtherIncomeKind.freelance,
      amount: 7000,
      receivedDate: DateTime(2026, 12, 9),
      status: OtherIncomeStatus.expected,
    );
    final received = await kit.salary.recordOtherIncome(
      actor: kit.amina,
      kind: OtherIncomeKind.rental,
      amount: 3000,
      receivedDate: DateTime(2026, 12, 10),
      status: OtherIncomeStatus.received,
    );
    final flow = await kit.salary.cashFlow(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(flow.salaryIn, 50000);
    expect(flow.otherIncomeIn, 3000);
    expect(kit.store.salaryPayments, hasLength(1));
    await kit.salary.editOtherIncome(
      actor: kit.amina,
      incomeId: received.id,
      amount: 2500,
      status: OtherIncomeStatus.received,
    );
    await kit.salary.deleteOtherIncome(actor: kit.amina, incomeId: received.id);
    final after = await kit.salary.cashFlow(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(after.otherIncomeIn, 0);
    expect(after.salaryIn, 50000);
  });

  test('household cash flow does not add earner balances or invent an opening balance', () async {
    final kit = _kit();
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
      earnerId: 'omar',
      amount: 40000,
      receivedDate: DateTime(2026, 12, 10),
    );
    kit.store.scheduled.clear();
    await kit.expenses.create(
      actor: kit.amina,
      title: 'Rent paid',
      amount: 80000,
      category: ExpenseCategory.rent,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.bank,
      currencyCode: 'PKR',
    );
    final flow = await kit.salary.cashFlow(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(flow.openingConfigured, isFalse);
    expect(flow.closingBalance, isNull);
    expect(flow.salaryIn, 140000);
    expect(flow.actualOut, 80000);
    expect(flow.salaryIn, isNot(100000 + 40000 + 100000 + 40000));
    await kit.salary.setOpeningBalance(actor: kit.amina, amount: 0);
    final zero = await kit.salary.cashFlow(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(zero.openingConfigured, isTrue);
    expect(zero.closingBalance, 0 + 140000 - 80000);
  });

  test('a shared recurring expense occurs once and a payment is not deducted twice', () async {
    final kit = _kit();
    await kit.settings.addEarnerSalary(
      actor: kit.amina,
      memberId: 'omar',
      amount: 40000,
      salaryDay: 20,
    );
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
    final rent = first.singleWhere((item) => item.templateId == 'rent');
    expect(rent.amount, 80000);
    kit.store.replaceTemplate(const RecurringExpenseTemplate(
      id: 'rent',
      name: 'Rent revised',
      defaultAmount: 99000,
      category: ExpenseCategory.rent,
    ));
    await kit.salary.ensureOccurrences(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(
      kit.store.activeLedger.recurringOccurrences
          .singleWhere((item) => item.templateId == 'rent')
          .amount,
      80000,
    );
    final expense = await kit.expenses.create(
      actor: kit.amina,
      title: 'Rent paid',
      amount: 80000,
      category: ExpenseCategory.rent,
      expenseDate: DateTime(2026, 12, 8),
      paymentMethod: ExpensePaymentMethod.bank,
      currencyCode: 'PKR',
    );
    await kit.salary.markOccurrencePaid(
      actor: kit.amina,
      occurrenceId: rent.id,
      expenseId: expense.id,
    );
    kit.store.scheduled.clear();
    final flow = await kit.salary.cashFlow(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(flow.actualOut, 80000);
    expect(flow.unpaidCommitments, 172000 - 80000);
  });

  test('savings contributions use the household currency and keep other currencies', () async {
    final kit = _kit();
    kit.store.scheduled.clear();
    final contributions = kit.store.activeLedger.savingsContributions;
    contributions.add(SavingsContribution(
      id: 'usd-only',
      householdId: 'household-demo',
      amount: 40,
      date: DateTime(2026, 12, 9),
      currencyCode: 'USD',
    ));
    final foreignOnly = await kit.salary.cashFlow(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(foreignOnly.currencyCode, 'PKR');
    expect(foreignOnly.savingsOut, 0);
    expect(foreignOnly.openingConfigured, isFalse);
    expect(foreignOnly.closingBalance, isNull);
    expect(foreignOnly.availableAfterReservations, isNull);
    expect(contributions.single.currencyCode, 'USD');
    expect(contributions.single.amount, 40);

    await kit.salary.recordSavings(
      actor: kit.amina,
      amount: 1500,
      date: DateTime(2026, 12, 8),
    );
    contributions.add(SavingsContribution(
      id: 'usd-mixed',
      householdId: 'household-demo',
      amount: 25,
      date: DateTime(2026, 12, 11),
      currencyCode: 'USD',
    ));
    contributions.add(SavingsContribution(
      id: 'legacy-pkr',
      householdId: 'household-demo',
      amount: 200,
      date: DateTime(2026, 12, 12),
    ));
    final mixed = await kit.salary.cashFlow(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(mixed.savingsOut, 1700);
    expect(mixed.salaryIn, 0);
    expect(mixed.otherIncomeIn, 0);
    expect(mixed.actualOut, 0);
    expect(mixed.openingConfigured, isFalse);
    expect(mixed.closingBalance, isNull);
    expect(
      contributions.map((item) => item.currencyCode),
      containsAll(<String?>['PKR', 'USD', null]),
    );

    await kit.salary.setOpeningBalance(actor: kit.amina, amount: 0);
    final withOpening = await kit.salary.cashFlow(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(withOpening.openingBalance, 0);
    expect(withOpening.savingsOut, 1700);
    expect(withOpening.closingBalance, -1700);
  });

  test('reservations and foreign currency are not treated as household rupees', () async {
    final kit = _kit();
    kit.store.scheduled.clear();
    kit.store.allocations.add(AllocationHold(
      id: 'hold-1',
      requestId: 'req-shoes',
      cycleId: '2026-12-07',
      estimatedAmount: 4500,
      createdAt: DateTime(2026, 12, 8),
    ));
    await kit.expenses.create(
      actor: kit.amina,
      title: 'Shoes',
      amount: 3000,
      category: ExpenseCategory.shopping,
      expenseDate: DateTime(2026, 12, 9),
      paymentMethod: ExpensePaymentMethod.cash,
      currencyCode: 'PKR',
      linkedAllocationId: 'hold-1',
    );
    kit.store.salaryPayments.add(SalaryPayment(
      id: 'usd-pay',
      salaryCycleId: '2026-12-07',
      amount: 50,
      currencyCode: 'USD',
      receivedDate: DateTime(2026, 12, 8),
      status: SalaryPaymentStatus.confirmed,
      earnerMemberId: 'amina',
    ));
    final flow = await kit.salary.cashFlow(
      actor: kit.amina,
      from: DateTime(2026, 12, 1),
      to: DateTime(2026, 12, 31),
    );
    expect(flow.salaryIn, 0);
    expect(flow.actualOut, 3000);
    expect(flow.outstandingReservations, 1500);
  });

  test('household ledgers and permissions stay separate', () async {
    final kit = _kit();
    final north = await kit.salary.openCurrent(actor: kit.amina, earnerId: 'amina');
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
    final khanProfile = kit.store.profileFor('household-khan');
    khanProfile.earners.single.expectedAmount = 120000;
    khanProfile.earners.single.salaryDay = 7;
    khanProfile.applyEarnerTotals();
    final khan = AppSession(member: kit.store.findMember('user-khan')!);
    kit.store.currentMemberId = 'user-khan';
    final khanCycle = await kit.salary.openCurrent(actor: khan, earnerId: 'user-khan');
    expect(khanCycle.start, north.start);
    expect(khanCycle.id, isNot(north.id));
    await kit.salary.recordPayment(
      actor: khan,
      earnerId: 'user-khan',
      amount: 10000,
      receivedDate: DateTime(2026, 12, 8),
    );
    expect(kit.store.ledgerFor('household-demo').salaryPayments, isEmpty);
    expect(kit.store.ledgerFor('household-khan').salaryPayments, hasLength(1));

    final hira = AppSession(member: kit.store.findMember('hira')!);
    kit.store.currentMemberId = 'amina';
    await _expectError<PermissionDeniedException>(
      kit.salary.openCurrent(actor: hira, earnerId: 'amina'),
    );
    await _expectError<PermissionDeniedException>(
      kit.salary.scheduleSalaryChange(
        actor: hira,
        memberId: 'amina',
        amount: 1000,
        salaryDay: 7,
        effectiveFrom: DateTime(2026, 12, 8),
      ),
    );
    await _expectError<PermissionDeniedException>(
      kit.expenses.create(
        actor: hira,
        title: 'Secret',
        amount: 100,
        category: ExpenseCategory.other,
        expenseDate: DateTime(2026, 12, 8),
        paymentMethod: ExpensePaymentMethod.cash,
        currencyCode: 'PKR',
      ),
    );
    await _expectError<PermissionDeniedException>(
      kit.salary.recordOtherIncome(
        actor: hira,
        kind: OtherIncomeKind.gift,
        amount: 100,
        receivedDate: DateTime(2026, 12, 8),
        status: OtherIncomeStatus.received,
      ),
    );
  });

  test('a failed ledger transaction restores the previous records', () {
    final kit = _kit();
    expect(() {
      LedgerTransaction.run(kit.store.activeLedger, () {
        kit.store.salaryPayments.add(SalaryPayment(
          id: 'temp',
          salaryCycleId: '2026-12-07',
          amount: 10,
          currencyCode: 'PKR',
          receivedDate: DateTime(2026, 12, 8),
          status: SalaryPaymentStatus.confirmed,
        ));
        throw const ValidationException('stop');
      });
    }, throwsA(isA<ValidationException>()));
    expect(kit.store.salaryPayments, isEmpty);
  });

  test('deactivating an earner keeps payments and drops future expected income', () async {
    final kit = _kit();
    await kit.settings.addEarnerSalary(
      actor: kit.amina,
      memberId: 'omar',
      amount: 40000,
      salaryDay: 20,
    );
    final open = await kit.salary.openCurrent(actor: kit.amina, earnerId: 'omar');
    await kit.salary.recordPayment(
      actor: kit.amina,
      earnerId: 'omar',
      amount: 40000,
      receivedDate: DateTime(2026, 12, 10),
    );
    await kit.settings.setEarnerActive(
      actor: kit.amina,
      memberId: 'omar',
      active: false,
    );
    final stored = await kit.salary.cycleOn(
      actor: kit.amina,
      earnerId: 'omar',
      date: DateTime(2026, 12, 10),
    );
    expect(stored.id, open.id);
    expect(stored.expectedSalary, 40000);
    expect(kit.store.salaryPayments.single.earnerMemberId, 'omar');
    await kit.settings.setEarnerActive(
      actor: kit.amina,
      memberId: 'omar',
      active: true,
    );
    expect(kit.store.salaryPayments.single.amount, 40000);
  });

  test('theme preference is restored and dark surfaces are not white', () async {
    final memory = MemoryThemePreferenceStore();
    final first = ProviderContainer(overrides: [
      themePreferenceStoreProvider.overrideWithValue(memory),
    ]);
    addTearDown(first.dispose);
    await first.read(themeModeControllerProvider.future);
    await first.read(themeModeControllerProvider.notifier).use(ThemeMode.dark);
    final second = ProviderContainer(overrides: [
      themePreferenceStoreProvider.overrideWithValue(memory),
    ]);
    addTearDown(second.dispose);
    expect(await second.read(themeModeControllerProvider.future), ThemeMode.dark);
    expect(AppTheme.darkScheme.brightness, Brightness.dark);
    expect(AppTheme.darkScheme.surface, isNot(const Color(0xFFFFFFFF)));
  });

  testWidgets('earner selection, cycle switching, and forms validate', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final aminaCurrent = calculator.monthly(
      householdId: 'household-demo',
      earnerId: 'amina',
      salaryDay: 7,
      date: DateTime(2026, 12, 8),
      currencyCode: 'PKR',
      expectedSalary: 250000,
    );
    final aminaPrevious = calculator.monthly(
      householdId: 'household-demo',
      earnerId: 'amina',
      salaryDay: 7,
      date: DateTime(2026, 11, 10),
      currencyCode: 'PKR',
    );
    final omarCurrent = calculator.monthly(
      householdId: 'household-demo',
      earnerId: 'omar',
      salaryDay: 20,
      date: DateTime(2026, 12, 8),
      currencyCode: 'PKR',
      expectedSalary: 40000,
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListView(
          children: [
            EarnerCycleBrowser(
              names: const {'amina': 'Amina', 'omar': 'Omar'},
              cycles: {
                'amina': [aminaPrevious, aminaCurrent],
                'omar': [omarCurrent],
              },
            ),
            PartialPaymentForm(onSubmit: (_) async {}),
            OtherIncomeForm(onSubmit: (_) async {}),
            HouseholdCashFlowCard(
              flow: HouseholdCashFlow(
                from: DateTime(2026, 12, 1),
                to: DateTime(2026, 12, 31),
                openingBalance: null,
                salaryIn: 50000,
                otherIncomeIn: 0,
                actualOut: 0,
                savingsOut: 0,
                unpaidCommitments: 0,
                outstandingReservations: 0,
                currencyCode: 'PKR',
              ),
            ),
            const UnconfiguredSalaryNotice(),
          ],
        ),
      ),
    ));
    expect(find.byKey(const Key('earner-option-omar')), findsOneWidget);
    expect(find.textContaining('7 Dec 2026 to 7 Nov 2026'), findsNothing);
    await tester.tap(find.byKey(const Key('cycle-next')));
    await tester.pump();
    expect(find.textContaining('7 Jan 2027'), findsOneWidget);
    await tester.tap(find.byKey(const Key('earner-option-omar')));
    await tester.pump();
    expect(find.textContaining('20 Dec 2026'), findsOneWidget);
    await tester.tap(find.byKey(const Key('payment-save')));
    await tester.pump();
    expect(find.byKey(const Key('payment-error')), findsOneWidget);
    await tester.tap(find.byKey(const Key('other-income-save')));
    await tester.pump();
    expect(find.byKey(const Key('other-income-error')), findsOneWidget);
    expect(find.text('Opening balance is not configured.'), findsOneWidget);
    expect(find.byKey(const Key('salary-unconfigured')), findsOneWidget);
    expect(find.textContaining('Expected Rs 40,000'), findsOneWidget);
  });
}

typedef _Kit = ({
  MockHouseholdStore store,
  MockIndependentSalaryRepository salary,
  MockSalarySettingsRepository settings,
  MockActualExpenseRepository expenses,
  AppSession amina,
});

_Kit _kit() {
  final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
  store.currentMemberId = 'amina';
  return (
    store: store,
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
