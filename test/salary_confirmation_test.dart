import 'dart:async';

import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/back_navigation.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/features/language_settings/domain/app_language.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/family_permissions/domain/family_access.dart';
import 'package:day_one_budget/features/home/presentation/home_screen.dart';
import 'package:day_one_budget/features/salary_planner/data/salary_planner_repository.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_confirmation_card.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_payment_history_screen.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('confirmed payments replace expected salary in the balance', () async {
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final salary = MockSalaryPlannerRepository(store);
    final amina = AppSession(member: store.findMember('amina')!);
    final omar = AppSession(member: store.findMember('omar')!);
    final hira = AppSession(member: store.findMember('hira')!);
    final memberWithEdit = AppSession(
      member: HouseholdMember(
        id: 'member-edit',
        name: 'Member',
        role: AppRole.householdMember,
        permissions: FamilyPermissions.earnerPlanner,
      ),
    );

    final empty = await salary.salarySummary(null);
    expect(empty.status, SalaryReceiptStatus.notReceived);
    expect(empty.expectedAmount, 250000);
    expect(empty.totalReceived, 0);
    expect(empty.pendingAmount, 250000);
    expect(empty.cycle.start, DateTime(2026, 12, 7));
    expect(empty.cycle.end, DateTime(2027, 1, 7));

    final unreceived = await salary.openCycle(null);
    expect(unreceived.salaryReceived, 0);
    expect(unreceived.expectedSalary, 250000);
    expect(unreceived.salaryPending, 250000);
    expect(unreceived.flexible, -183500);

    await expectError<PermissionDeniedException>(
      salary.confirmSalary(
        actor: hira,
        amount: 150000,
        receivedDate: DateTime(2026, 12, 8),
      ),
    );
    await expectError<PermissionDeniedException>(
      salary.confirmSalary(
        actor: memberWithEdit,
        amount: 150000,
        receivedDate: DateTime(2026, 12, 8),
      ),
    );
    expect(store.salaryPayments, isEmpty);

    await expectError<ValidationException>(
      salary.confirmSalary(
        actor: amina,
        amount: 0,
        receivedDate: DateTime(2026, 12, 8),
      ),
    );
    await expectError<ValidationException>(
      salary.confirmSalary(
        actor: amina,
        amount: 1000,
        receivedDate: DateTime(2026, 12, 1),
      ),
    );

    final first = await salary.confirmSalary(
      actor: omar,
      amount: 150000,
      receivedDate: DateTime(2026, 12, 7),
      paymentMethod: SalaryPaymentMethod.bankTransfer,
      notes: 'First transfer',
    );
    expect(first.status, SalaryReceiptStatus.partial);
    expect(first.totalReceived, 150000);
    expect(first.pendingAmount, 100000);
    expect(first.payments, hasLength(1));

    final second = await salary.confirmSalary(
      actor: amina,
      amount: 85000,
      receivedDate: DateTime(2026, 12, 10),
      paymentMethod: SalaryPaymentMethod.cash,
    );
    expect(store.salaryPayments, hasLength(2));
    expect(store.salaryPayments.first.amount, 150000);
    expect(store.salaryPayments.first.notes, 'First transfer');
    expect(second.totalReceived, 235000);
    expect(second.pendingAmount, 15000);
    expect(second.status, SalaryReceiptStatus.partial);

    final partialBudget = await salary.openCycle(null);
    expect(partialBudget.salaryReceived, 235000);
    expect(partialBudget.salaryPending, 15000);
    expect(partialBudget.flexible, 51500);

    final full = await salary.confirmSalary(
      actor: amina,
      amount: 15000,
      receivedDate: DateTime(2026, 12, 12),
    );
    expect(full.status, SalaryReceiptStatus.received);
    expect(full.pendingAmount, 0);
    expect(full.totalReceived, 250000);
    expect(store.salaryPayments, hasLength(3));

    final fullBudget = await salary.openCycle(null);
    expect(fullBudget.flexible, 66500);

    store.salaryPayments.add(
      SalaryPayment(
        id: 'pay-extra',
        salaryCycleId: '2026-12-07',
        amount: 20000,
        currencyCode: householdCurrencyCode,
        receivedDate: DateTime(2026, 12, 15),
        status: SalaryPaymentStatus.confirmed,
      ),
    );
    final above = await salary.salarySummary(null);
    expect(above.totalReceived, 270000);
    expect(above.pendingAmount, 0);
    expect(above.status, SalaryReceiptStatus.aboveExpected);
    expect(above.aboveExpected, isTrue);

    final aboveBudget = await salary.openCycle(null);
    expect(aboveBudget.salaryReceived, 270000);
    expect(aboveBudget.flexible, 86500);

    store.salaryPayments.add(
      SalaryPayment(
        id: 'pay-nov',
        salaryCycleId: '2026-11-07',
        amount: 90000,
        currencyCode: householdCurrencyCode,
        receivedDate: DateTime(2026, 11, 10),
        status: SalaryPaymentStatus.confirmed,
      ),
    );
    final november = await salary.salarySummary('2026-11-07');
    final december = await salary.salarySummary('2026-12-07');
    expect(november.payments.single.amount, 90000);
    expect(november.totalReceived, 90000);
    expect(december.totalReceived, 270000);
    expect(december.payments, hasLength(4));
    expect(wholeRupees('150.50'), isNull);
    expect(wholeRupees('150000'), 150000);
  });

  testWidgets('dashboard confirms partial then full salary', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final container = _container(store);
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.notifier).signIn(
          'amina',
          pin: MockAccess.aminaPin,
        );
    final router = _router();
    addTearDown(router.dispose);

    await tester.pumpWidget(_app(container, router));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Salary not received'), findsOneWidget);
    expect(find.text('Not received'), findsOneWidget);
    expect(find.text('Rs 250,000'), findsWidgets);
    expect(find.text('7 Dec 2026 to 7 Jan 2027'), findsOneWidget);
    expect(find.byKey(const Key('salary-primary-action')), findsOneWidget);

    await _confirm(tester, '150000');
    expect(find.text('Partially received'), findsOneWidget);
    expect(find.text('Rs 150,000'), findsWidgets);
    expect(find.text('Rs 100,000'), findsWidgets);
    expect(find.text('Add another payment'), findsOneWidget);

    final partial = await container
        .read(salaryPlannerRepositoryProvider)
        .openCycle(null);
    expect(partial.salaryReceived, 150000);
    expect(partial.flexible, -33500);

    await _confirm(tester, '100000');
    expect(find.byKey(const Key('salary-status-received')), findsOneWidget);
    expect(find.text('Rs 0'), findsWidgets);
    expect(find.byKey(const Key('salary-primary-action')), findsNothing);
    expect(store.salaryPayments, hasLength(2));
    expect(store.salaryPayments.first.amount, 150000);
  });

  testWidgets('invalid amount stays on the sheet', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final container = _container(store);
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.notifier).signIn(
          'amina',
          pin: MockAccess.aminaPin,
        );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byKey(const Key('salary-primary-action')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await _tapSubmit(tester);
    expect(find.text('Enter an amount greater than zero.'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('salary-amount')), '150.50');
    await _tapSubmit(tester);
    await tester.pump();
    expect(find.text('Enter a valid number.'), findsOneWidget);
    expect(store.salaryPayments, isEmpty);
  });

  testWidgets('a second tap does not save two payments', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final gate = Completer<void>();
    store.beforeSalaryConfirm = () => gate.future;
    final container = _container(store);
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.notifier).signIn(
          'amina',
          pin: MockAccess.aminaPin,
        );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('salary-primary-action')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.enterText(find.byKey(const Key('salary-amount')), '150000');
    await _tapSubmit(tester);
    await tester.tap(find.byKey(const Key('salary-confirm-submit')));
    await tester.pump();
    expect(store.salaryPayments, isEmpty);
    gate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(store.salaryPayments, hasLength(1));
  });

  testWidgets('history keeps each salary cycle', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    store.salaryPayments.add(
      SalaryPayment(
        id: 'pay-nov',
        salaryCycleId: '2026-11-07',
        amount: 90000,
        currencyCode: householdCurrencyCode,
        receivedDate: DateTime(2026, 11, 10),
        paymentMethod: SalaryPaymentMethod.cash,
        notes: 'November cash',
        status: SalaryPaymentStatus.confirmed,
      ),
    );
    final container = _container(store);
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.notifier).signIn(
          'amina',
          pin: MockAccess.aminaPin,
        );
    final router = _router();
    addTearDown(router.dispose);
    await tester.pumpWidget(_app(container, router));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byKey(const Key('view-salary-history')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.text('No salary payments recorded for this cycle.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('cycle-chip-2026-11-07')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Rs 90,000'), findsWidgets);
    expect(find.text('November cash'), findsOneWidget);
    expect(
      find.text('No salary payments recorded for this cycle.'),
      findsNothing,
    );

    await tester.tap(find.byKey(const Key('cycle-chip-2026-12-07')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(
      find.text('No salary payments recorded for this cycle.'),
      findsOneWidget,
    );
    expect(store.salaryPayments.single.amount, 90000);
  });

  testWidgets('android back leaves salary history', (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final container = _container(store);
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.notifier).signIn(
          'amina',
          pin: MockAccess.aminaPin,
        );
    final router = _router();
    addTearDown(router.dispose);
    await tester.pumpWidget(_app(container, router));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('view-salary-history')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Salary payments'), findsWidgets);

    final handled = await tester.binding.handlePopRoute();
    expect(handled, isTrue);
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('salary-confirmation-card')), findsOneWidget);
  });

  testWidgets('a member without salary access sees no confirm action',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final container = _container(store);
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.notifier).signIn(
          'hira',
          pin: MockAccess.hiraPin,
        );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: HomeScreen()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(const Key('salary-primary-action')), findsNothing);
    expect(find.byKey(const Key('salary-confirmation-card')), findsNothing);
    expect(
      find.text(
        'Requests wait for an authorized earner. Nothing is purchased automatically.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('salary card works in light and dark themes', (tester) async {
    final summary = _openSummary();
    const strings = AppStrings(AppLanguage.english);

    Future<void> pump(ThemeData theme) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: SalaryConfirmationCard(
              summary: summary,
              strings: strings,
              canConfirm: true,
              onConfirm: () {},
              onHistory: () {},
            ),
          ),
        ),
      );
    }

    await pump(ThemeData.light());
    expect(find.text('Confirm salary received'), findsOneWidget);
    expect(find.text('Salary not received'), findsOneWidget);

    await pump(ThemeData.dark());
    expect(find.text('Confirm salary received'), findsOneWidget);
    expect(find.text('Not received'), findsOneWidget);
    expect(find.text('Rs 250,000'), findsWidgets);
  });
}

SalarySummary _openSummary() {
  final cycle = SalaryCycle(
    id: '2026-12-07',
    start: DateTime(2026, 12, 7),
    end: DateTime(2027, 1, 7),
    income: 250000,
  );
  return SalarySummary(
    cycle: cycle,
    expectedAmount: 250000,
    payments: const [],
    timeline: [cycle],
    today: DateTime(2026, 12, 8),
    isCurrent: true,
  );
}

ProviderContainer _container(MockHouseholdStore store) {
  return ProviderContainer(
    overrides: [
      tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
      mockStoreProvider.overrideWithValue(store),
    ],
  );
}

GoRouter _router() {
  return GoRouter(
    initialLocation: RoutePaths.home,
    routes: [
      GoRoute(
        path: RoutePaths.home,
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: RoutePaths.salary,
        builder: (context, state) =>
            const Scaffold(body: Text('planner-root')),
        routes: [
          GoRoute(
            path: 'history',
            builder: (context, state) => const BackNavigation(
              child: SalaryPaymentHistoryScreen(),
            ),
          ),
        ],
      ),
    ],
  );
}

Widget _app(ProviderContainer container, GoRouter router) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: router),
  );
}

Future<void> _confirm(WidgetTester tester, String amount) async {
  await tester.tap(find.byKey(const Key('salary-primary-action')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await tester.enterText(find.byKey(const Key('salary-amount')), amount);
  await _tapSubmit(tester);
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _tapSubmit(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('salary-confirm-submit')));
  await tester.pump();
}

Future<void> expectError<T extends Object>(Future<Object?> future) async {
  try {
    await future;
    fail('expected $T');
  } on T {
    return;
  }
}
