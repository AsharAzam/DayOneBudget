import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/approvals/domain/approval_record.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/purchase_scheduler/domain/scheduled_purchase.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/cycle_budget.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:day_one_budget/features/salary_planner/presentation/planner_panels.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_planner_screen.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('salary cycles run from one salary date to the next', () {
    const calculator = SalaryCycleCalculator();
    final cycle = calculator.cycleContaining(
      salaryDay: 7,
      income: 250000,
      date: DateTime(2026, 12, 8),
    );
    expect(cycle.start, DateTime(2026, 12, 7));
    expect(cycle.end, DateTime(2027, 1, 7));
    expect(cycle.contains(DateTime(2026, 12, 7)), isTrue);
    expect(cycle.contains(DateTime(2027, 1, 6)), isTrue);
    expect(cycle.contains(DateTime(2027, 1, 7)), isFalse);
    expect(cycle.contains(DateTime(2026, 12, 1)), isFalse);

    final previous = calculator.cycleContaining(
      salaryDay: 7,
      income: 250000,
      date: cycle.start.subtract(const Duration(days: 1)),
    );
    expect(previous.start, DateTime(2026, 11, 7));
    expect(previous.end, DateTime(2026, 12, 7));

    final february = calculator.cycleContaining(
      salaryDay: 31,
      income: 1,
      date: DateTime(2024, 2, 15),
    );
    expect(february.start, DateTime(2024, 1, 31));
    expect(february.end, DateTime(2024, 2, 29));
  });

  test('flexible balance uses the approved hold and ignores waiting requests',
      () {
    final cycle = SalaryCycle(
      id: '2026-12-07',
      start: DateTime(2026, 12, 7),
      end: DateTime(2027, 1, 7),
      income: 1000,
    );
    final urgent = _request(
      id: 'urgent',
      name: 'Milk',
      price: 100,
      priority: RequestPriority.urgent,
      status: RequestStatus.approved,
      neededBy: DateTime(2026, 12, 1),
    );
    final normal = _request(
      id: 'normal',
      name: 'Tea',
      price: 40,
      priority: RequestPriority.normal,
      status: RequestStatus.approved,
      neededBy: DateTime(2026, 12, 20),
    );
    final pending = _request(
      id: 'pending',
      name: 'Soap',
      price: 999,
      priority: RequestPriority.high,
      status: RequestStatus.pending,
      neededBy: DateTime(2026, 12, 9),
    );
    final deferred = _request(
      id: 'later',
      name: 'Filter',
      price: 888,
      priority: RequestPriority.low,
      status: RequestStatus.deferred,
      neededBy: DateTime(2026, 11, 1),
    );
    final budget = const CycleBudgetCalculator().build(
      cycle: cycle,
      today: DateTime(2026, 12, 8),
      isCurrent: true,
      isPreview: false,
      expenses: [
        CycleExpense(
          id: 'rent',
          cycleId: cycle.id,
          templateId: 'rent',
          name: 'Rent',
          amount: 400,
          category: ExpenseCategory.rent,
          isRecurringInstance: true,
        ),
      ],
      requests: [normal, pending, deferred, urgent],
      allocations: [
        AllocationHold(
          id: 'hold',
          requestId: urgent.id,
          cycleId: cycle.id,
          estimatedAmount: 80,
          createdAt: DateTime(2026, 12, 8),
        ),
      ],
      carryForward: [
        CarryForwardItem(
          id: 'carry',
          requestId: deferred.id,
          targetCycleId: cycle.id,
          reason: 'Next bill',
          createdAt: DateTime(2026, 12, 1),
        ),
      ],
      scheduled: [
        ScheduledPurchase(
          id: 'bill',
          name: 'Internet',
          estimatedAmount: 100,
          plannedDate: DateTime(2026, 12, 10),
          note: '',
        ),
      ],
      savings: 50,
      timeline: [cycle],
    );

    expect(budget.salaryReceived, 1000);
    expect(budget.fixedExpenses, 400);
    expect(budget.approvedAllocated, 80);
    expect(budget.installments, 100);
    expect(budget.savings, 50);
    expect(budget.flexible, 370);
    expect(budget.approvedLines.map((line) => line.request.id),
        ['urgent', 'normal']);
    expect(budget.approvedLines.first.amount, 80);
    expect(budget.approvedLines.first.overdue, isTrue);
    expect(budget.approvedLines.last.overdue, isFalse);
    expect(budget.waitingLines.map((line) => line.request.id),
        ['pending', 'later']);
    expect(budget.waitingLines.last.carriedForward, isTrue);
    expect(budget.ideas, hasLength(3));
    expect(budget.ideas.map((idea) => idea.kind), [
      AllocationIdeaKind.urgentFirst,
      AllocationIdeaKind.protectSavings,
      AllocationIdeaKind.holdForNext,
    ]);
    expect(budget.ideas.last.suggestedRequestTotal, 0);
  });

  test('allocate and defer are explicit and closed cycles stay unchanged',
      () async {
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    _receiveExpected(store, DateTime(2026, 12, 8));
    _receiveExpected(store, DateTime(2026, 11, 7));
    final salary = MockSalaryPlannerRepository(store);
    final amina = AppSession(member: store.findMember('amina')!);
    final omar = AppSession(member: store.findMember('omar')!);
    final hira = AppSession(member: store.findMember('hira')!);
    store.replaceRequest(
      _stored(store, 'req-shoes').copyWith(
        status: RequestStatus.approved,
        priority: RequestPriority.urgent,
      ),
    );

    final before = await salary.openCycle(null);
    expect(formatDayMonthYear(before.cycle.start), '7 Dec 2026');
    expect(formatDayMonthYear(before.cycle.end), '7 Jan 2027');
    expect(before.flexible, 66500);
    expect(before.approvedAllocated, 0);
    expect(before.installments, 11500);
    expect(before.waitingLines.map((line) => line.request.id),
        containsAll(['req-rice', 'req-filter']));

    final november = await salary.openCycle(before.timeline.first.id);
    expect(november.cycle.start, DateTime(2026, 11, 7));
    expect(november.fixedExpenses, 172000);
    expect(november.flexible, 78000);

    await expectError<PermissionDeniedException>(
      salary.allocateRequest(actor: hira, requestId: 'req-shoes'),
    );
    await expectError<ValidationException>(
      salary.allocateRequest(actor: amina, requestId: 'req-rice'),
    );

    final allocated =
        await salary.allocateRequest(actor: amina, requestId: 'req-shoes');
    expect(allocated.flexible, 62000);
    expect(allocated.approvedAllocated, 4500);
    expect(
        store.templates.firstWhere((item) => item.id == 'rent').defaultAmount,
        80000);
    expect(store.household.salaryAmount, 250000);
    expect(store.scheduled, hasLength(2));

    store.replaceRequest(_stored(store, 'req-shoes').copyWith(estimatedPrice: 9999));
    final repeated =
        await salary.allocateRequest(actor: amina, requestId: 'req-shoes');
    expect(repeated.flexible, 62000);
    expect(
      store.allocations.singleWhere((item) => item.requestId == 'req-shoes').estimatedAmount,
      4500,
    );

    final rent = allocated.expenses.firstWhere((item) => item.templateId == 'rent');
    await salary.updateExpense(
      actor: amina,
      expenseId: rent.id,
      amount: 81000,
      updateFutureAmount: false,
    );
    expect(
        store.templates.firstWhere((item) => item.id == 'rent').defaultAmount,
        80000);
    final december = await salary.openCycle('2026-12-07');
    expect(
        december.expenses.firstWhere((item) => item.templateId == 'rent').amount,
        81000);
    final novemberAgain = await salary.openCycle('2026-11-07');
    expect(
      novemberAgain.expenses
          .firstWhere((item) => item.templateId == 'rent')
          .amount,
      80000,
    );

    await expectError<PermissionDeniedException>(
      salary.deferApproved(
        actor: omar,
        requestId: 'req-shoes',
        reason: 'Later',
        targetCycleStart: DateTime(2027, 1, 7),
      ),
    );
    final deferred = await salary.deferApproved(
      actor: amina,
      requestId: 'req-shoes',
      reason: 'Next salary',
      targetCycleStart: DateTime(2027, 1, 7),
    );
    expect(deferred.flexible, 65500);
    expect(store.allocations.any((item) => item.requestId == 'req-shoes'),
        isFalse);
    expect(
        store.carryForward.any((item) => item.requestId == 'req-shoes'), isTrue);
    expect(_stored(store, 'req-shoes').status, RequestStatus.deferred);
    expect(
        store.templates.firstWhere((item) => item.id == 'rent').defaultAmount,
        80000);
  });

  testWidgets('the planner allocates inside the open salary cycle',
      (tester) async {
    tester.view.physicalSize = const Size(430, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    _receiveExpected(store, DateTime(2026, 12, 8));
    _receiveExpected(store, DateTime(2026, 11, 7));
    store.replaceRequest(
      _stored(store, 'req-shoes').copyWith(
        status: RequestStatus.approved,
        priority: RequestPriority.urgent,
        neededBy: DateTime(2026, 12, 1),
      ),
    );
    store.replaceRequest(
      _stored(store, 'req-rice').copyWith(status: RequestStatus.approved),
    );
    store.requests.add(
      _request(
        id: 'req-soap',
        name: 'Hand soap',
        price: 250,
        priority: RequestPriority.low,
        status: RequestStatus.pending,
        neededBy: DateTime(2026, 12, 20),
      ),
    );
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        mockStoreProvider.overrideWithValue(store),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.notifier).signIn(
          'amina',
          pin: MockAccess.aminaPin,
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SalaryPlannerScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('7 Dec 2026 to 7 Jan 2027'), findsOneWidget);
    expect(find.text('1 Dec 2026 to 31 Dec 2026'), findsNothing);
    expect(_amount('flexible-balance'), 'Rs 66,500');
    expect(_amount('salary-received'), 'Rs 250,000');
    expect(_amount('fixed-expenses'), 'Rs 172,000');
    expect(_amount('installments'), 'Rs 11,500');
    expect(find.text('2 waiting'), findsOneWidget);
    expect(find.text('Overdue'), findsOneWidget);
    expect(find.text('Carried forward'), findsOneWidget);
    expect(find.text('Placeholder only. Nothing is allocated or purchased until you choose.'),
        findsOneWidget);
    expect(find.text('Urgent first'), findsOneWidget);
    expect(find.text('Protect savings'), findsOneWidget);
    expect(find.text('Hold for the next cycle'), findsOneWidget);
    expect(find.byKey(const Key('allocate-req-rice')), findsOneWidget);
    expect(find.byKey(const Key('allocate-req-soap')), findsNothing);
    expect(find.byKey(const Key('allocate-req-filter')), findsNothing);
    expect(
      tester.getTopLeft(find.text('School shoes')).dy,
      lessThan(tester.getTopLeft(find.text('Rice 10kg')).dy),
    );

    await tester.tap(find.byKey(const Key('allocate-req-shoes')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(_amount('flexible-balance'), 'Rs 62,000');
    expect(_amount('approved-requests'), 'Rs 4,500');
    await _jumpPlanner(tester, toEnd: true);
    expect(find.text('Rs 80,000'), findsWidgets);
    await _jumpPlanner(tester, toEnd: false);
    expect(
        store.templates.firstWhere((item) => item.id == 'rent').defaultAmount,
        80000);
    expect(store.household.salaryAmount, 250000);
    expect(store.scheduled, hasLength(2));
    expect(
      store.allocations.single.estimatedAmount,
      4500,
    );

    store.replaceRequest(
        _stored(store, 'req-shoes').copyWith(estimatedPrice: 9999));
    container.read(householdEpochProvider.notifier).bump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(_amount('flexible-balance'), 'Rs 62,000');
    expect(store.allocations.single.estimatedAmount, 4500);

    await _jumpPlanner(tester, toEnd: false);
    await tester.tap(find.byKey(const Key('cycle-chip-2026-11-07')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('7 Nov 2026 to 7 Dec 2026'), findsOneWidget);
    expect(find.text('This salary cycle is kept as it was.'), findsOneWidget);
    expect(_amount('flexible-balance'), 'Rs 78,000');
    expect(find.byKey(const Key('allocate-req-shoes')), findsNothing);
    expect(store.allocations.single.cycleId, '2026-12-07');

    await tester.tap(find.byKey(const Key('cycle-chip-2026-12-07')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(_amount('flexible-balance'), 'Rs 62,000');

    await _jumpPlanner(tester, toEnd: false);
    await tester.tap(find.byKey(const Key('defer-req-shoes')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(DeferRequestSheet.confirmKey));
    await tester.pump();
    expect(find.text('Enter a reason before deferring this request.'),
        findsOneWidget);
    await tester.enterText(
        find.byKey(DeferRequestSheet.reasonKey), 'After this salary');
    await tester.tap(find.byKey(DeferRequestSheet.confirmKey));
    await tester.pump();
    expect(find.text('Choose the salary cycle that should carry this request.'),
        findsOneWidget);
    await tester.tap(find.byKey(const Key('target-cycle-2027-01-07')));
    await tester.pump();
    await tester.tap(find.byKey(DeferRequestSheet.confirmKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(_amount('flexible-balance'), 'Rs 66,500');
    expect(store.allocations, isEmpty);
    expect(
        store.carryForward.any((item) => item.requestId == 'req-shoes'), isTrue);
    expect(_stored(store, 'req-shoes').status, RequestStatus.deferred);
    expect(
        store.templates.firstWhere((item) => item.id == 'rent').defaultAmount,
        80000);
    expect(store.scheduled, hasLength(2));
  });
}

void _receiveExpected(MockHouseholdStore store, DateTime date) {
  final cycle = store.calculator.cycleContaining(
    salaryDay: store.household.salaryDay,
    income: store.household.salaryAmount,
    date: date,
  );
  store.salaryPayments.add(
    SalaryPayment(
      id: 'pay-${cycle.id}',
      salaryCycleId: cycle.id,
      amount: cycle.income.round(),
      currencyCode: householdCurrencyCode,
      receivedDate: cycle.start,
      status: SalaryPaymentStatus.confirmed,
    ),
  );
}

Future<void> _jumpPlanner(WidgetTester tester, {required bool toEnd}) async {
  final finder = find
      .descendant(
        of: find.byKey(const Key('planner-scroll')),
        matching: find.byType(Scrollable),
      )
      .first;
  final position = tester.state<ScrollableState>(finder).position;
  position.jumpTo(toEnd ? position.maxScrollExtent : 0);
  await tester.pump();
}

String _amount(String key) {
  final finder = find.descendant(
    of: find.byKey(Key(key)),
    matching: find.byType(Text),
  );
  final texts = finder.evaluate().map((element) {
    final widget = element.widget;
    return widget is Text ? widget.data : null;
  }).whereType<String>();
  return texts.firstWhere((text) => text.startsWith('Rs '));
}

PurchaseRequest _stored(MockHouseholdStore store, String id) {
  return store.requests.firstWhere((request) => request.id == id);
}

PurchaseRequest _request({
  required String id,
  required String name,
  required double price,
  required RequestPriority priority,
  required RequestStatus status,
  required DateTime neededBy,
}) {
  return PurchaseRequest(
    id: id,
    householdId: 'household-demo',
    requesterId: 'hira',
    requesterName: 'Hira Qureshi',
    productName: name,
    category: ExpenseCategory.household,
    estimatedPrice: price,
    priority: priority,
    status: status,
    note: '',
    neededBy: neededBy,
    createdAt: DateTime(2026, 12, 8),
    fromSmartScan: false,
  );
}

Future<void> expectError<T extends Object>(Future<Object?> future) async {
  try {
    await future;
    fail('Expected $T');
  } on T {
    return;
  }
}
