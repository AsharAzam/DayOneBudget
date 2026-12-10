import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/core/mock/mock_household_store.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/approvals/presentation/approval_detail_screen.dart';
import 'package:day_one_budget/features/approvals/presentation/approval_history_screen.dart';
import 'package:day_one_budget/features/approvals/presentation/household_requests_inbox_screen.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/household_requests/presentation/my_requests_screen.dart';
import 'package:day_one_budget/features/household_requests/presentation/request_detail_screen.dart';
import 'package:day_one_budget/features/notifications/domain/app_notification.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('an authorized earner can approve, defer, and reject', (tester) async {
    tester.view.physicalSize = const Size(430, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final expenses = [for (final expense in store.cycleExpenses) expense.amount];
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
    final router = GoRouter(
      initialLocation: RoutePaths.approvals,
      routes: [
        GoRoute(
          path: RoutePaths.approvals,
          builder: (context, state) => const HouseholdRequestsInboxScreen(),
          routes: [
            GoRoute(
              path: 'history',
              builder: (context, state) => const ApprovalHistoryScreen(),
            ),
            GoRoute(
              path: ':requestId',
              builder: (context, state) => ApprovalDetailScreen(
                requestId: state.pathParameters['requestId']!,
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('2 pending approval'), findsOneWidget);
    expect(find.text('School shoes'), findsOneWidget);
    expect(find.text('Rice 10kg'), findsOneWidget);
    expect(find.text('Water filter cartridge'), findsNothing);

    await tester.enterText(
      find.byKey(HouseholdRequestsInboxScreen.searchKey),
      'Rice',
    );
    await tester.pump();
    expect(find.text('School shoes'), findsNothing);
    expect(find.text('Rice 10kg'), findsOneWidget);
    await tester.enterText(find.byKey(HouseholdRequestsInboxScreen.searchKey), '');
    await tester.pump();

    await tester.tap(find.text('School shoes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(ApprovalDetailScreen.approveKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Approve').last);
    await tester.pump();
    await tester.pump();
    expect(find.text('Approved'), findsWidgets);
    expect(find.text('Available for this salary cycle. Salary is not deducted.'),
        findsOneWidget);
    expect(store.requests.firstWhere((item) => item.id == 'req-shoes').status,
        RequestStatus.approved);
    expect(store.allocations.map((item) => item.requestId), contains('req-shoes'));
    expect([for (final expense in store.cycleExpenses) expense.amount], expenses);
    expect(store.household.salaryAmount, 250000);
    expect(
      store.notifications.map((item) => item.kind),
      contains(NotificationKind.requestApproved),
    );

    router.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Rice 10kg'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(ApprovalDetailScreen.deferKey));
    await tester.pump();
    await tester.tap(find.byKey(ApprovalDetailScreen.confirmDeferKey));
    await tester.pump();
    expect(
      find.text('Enter a reason before deferring this request.'),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(ApprovalDetailScreen.reasonKey),
      'After the bill',
    );
    await tester.tap(find.byKey(ApprovalDetailScreen.confirmDeferKey));
    await tester.pump();
    expect(
      find.text('Choose the salary cycle that should carry this request.'),
      findsOneWidget,
    );
    final next = store.calculator.upcoming(
      salaryDay: store.household.salaryDay,
      income: store.household.salaryAmount,
      from: store.today(),
    )[1];
    await tester.tap(find.byKey(Key('target-cycle-${next.id}')));
    await tester.pump();
    await tester.tap(find.byKey(ApprovalDetailScreen.confirmDeferKey));
    await tester.pump();
    await tester.pump();
    expect(find.text('Deferred'), findsWidgets);
    expect(
      store.carryForward.map((item) => item.requestId),
      contains('req-rice'),
    );
    expect(store.allocations.map((item) => item.requestId), isNot(contains('req-rice')));

    router.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Deferred'));
    await tester.pump();
    await tester.tap(find.text('Water filter cartridge'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(ApprovalDetailScreen.rejectKey));
    await tester.pump();
    await tester.tap(find.byKey(ApprovalDetailScreen.confirmRejectKey));
    await tester.pump();
    expect(find.text('Enter a reason before rejecting this request.'), findsOneWidget);
    expect(
      store.requests.firstWhere((item) => item.id == 'req-filter').status,
      RequestStatus.deferred,
    );
    await tester.enterText(
      find.byKey(ApprovalDetailScreen.reasonKey),
      'Not needed this year',
    );
    await tester.tap(find.byKey(ApprovalDetailScreen.confirmRejectKey));
    await tester.pump();
    await tester.pump();
    expect(find.text('Rejected'), findsWidgets);
    expect(
      store.requests.firstWhere((item) => item.id == 'req-filter').status,
      RequestStatus.rejected,
    );
    expect(
      store.carryForward.map((item) => item.requestId),
      isNot(contains('req-filter')),
    );
    expect(
      store.approvalHistory.where((event) => event.requestId == 'req-filter').length,
      greaterThan(1),
    );
    expect([for (final expense in store.cycleExpenses) expense.amount], expenses);
  });

  testWidgets('a household member sees only their own requests', (tester) async {
    final store = MockHouseholdStore(clock: () => DateTime(2026, 12, 8));
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        mockStoreProvider.overrideWithValue(store),
      ],
    );
    addTearDown(container.dispose);
    await container.read(sessionControllerProvider.notifier).signIn(
          'hira',
          pin: MockAccess.hiraPin,
        );
    final router = GoRouter(
      initialLocation: RoutePaths.requests,
      routes: [
        GoRoute(
          path: RoutePaths.requests,
          builder: (context, state) => const MyRequestsScreen(),
          routes: [
            GoRoute(
              path: ':requestId',
              builder: (context, state) => RequestDetailScreen(
                requestId: state.pathParameters['requestId']!,
              ),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('School shoes'), findsOneWidget);
    expect(find.text('Rice 10kg'), findsNothing);
    final fab = find.byType(FloatingActionButton);
    expect(fab, findsOneWidget);
    final fabRect = tester.getRect(fab);
    final view = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(fabRect.center.dx, greaterThan(view.width / 2));
    expect(fabRect.bottom, greaterThan(view.height - 96));
    expect(
      tester.getTopLeft(find.text('School shoes')).dy,
      lessThan(fabRect.top),
    );
    expect(find.byKey(ApprovalDetailScreen.approveKey), findsNothing);
    await tester.tap(find.text('School shoes'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Requested by'), findsOneWidget);
    expect(find.text('Hira Qureshi'), findsWidgets);
    expect(find.byKey(ApprovalDetailScreen.approveKey), findsNothing);
  });
}
