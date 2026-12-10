import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/app_router.dart';
import 'package:day_one_budget/app/router/back_navigation.dart';
import 'package:day_one_budget/app/router/back_policy.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/auth/presentation/auth_controller.dart';
import 'package:day_one_budget/features/auth/presentation/auth_screens.dart';
import 'package:day_one_budget/features/session/presentation/member_pin_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('root screens confirm exit and inner screens keep a parent', () {
    for (final root in BackPolicy.shellRoots) {
      final decision = BackPolicy.decide(location: root, canPop: true);
      expect(decision.kind, BackKind.confirmExit, reason: root);
    }
    for (final root in [
      RoutePaths.welcome,
      RoutePaths.familySetup,
      RoutePaths.continueAs,
      RoutePaths.verifyEmail,
    ]) {
      expect(
        BackPolicy.decide(location: root, canPop: true).kind,
        BackKind.confirmExit,
        reason: root,
      );
    }

    expect(
      BackPolicy.decide(location: RoutePaths.signIn, canPop: true).kind,
      BackKind.pop,
    );
    expect(
      BackPolicy.decide(location: RoutePaths.signIn, canPop: false).parent,
      RoutePaths.welcome,
    );
    expect(
      BackPolicy.decide(location: RoutePaths.signUp, canPop: false).parent,
      RoutePaths.welcome,
    );
    expect(
      BackPolicy.decide(location: RoutePaths.forgotPassword, canPop: false)
          .parent,
      RoutePaths.signIn,
    );
    expect(
      BackPolicy.decide(location: RoutePaths.createFamily, canPop: false)
          .parent,
      RoutePaths.familySetup,
    );
    expect(
      BackPolicy.decide(location: RoutePaths.joinFamily, canPop: false).parent,
      RoutePaths.familySetup,
    );
    expect(
      BackPolicy.decide(location: '${RoutePaths.continueAs}/amina', canPop: true)
          .kind,
      BackKind.pop,
    );
    expect(
      BackPolicy.decide(
        location: '${RoutePaths.continueAs}/amina',
        canPop: false,
      ).parent,
      RoutePaths.continueAs,
    );
    expect(
      BackPolicy.decide(location: RoutePaths.requestNew, canPop: true).kind,
      BackKind.pop,
    );
    expect(
      BackPolicy.decide(location: RoutePaths.salaryHistory, canPop: false)
          .parent,
      RoutePaths.salary,
    );
    expect(
      BackPolicy.decide(location: RoutePaths.approvalHistory, canPop: false)
          .parent,
      RoutePaths.approvals,
    );
    expect(
      BackPolicy.decide(location: RoutePaths.notifications, canPop: false)
          .parent,
      RoutePaths.more,
    );
    expect(
      BackPolicy.decide(location: RoutePaths.assistant, canPop: false).parent,
      RoutePaths.more,
    );
    expect(
      BackPolicy.decide(location: RoutePaths.scanPreview, canPop: false).parent,
      RoutePaths.scan,
    );
  });

  testWidgets('back from each top-level tab asks before exit', (tester) async {
    final exits = await _mockExit();
    addTearDown(() => _clearExitMock());
    final router = _router();
    addTearDown(router.dispose);
    await tester.pumpWidget(_scope(_routerApp(router)));
    await tester.pump();
    for (final root in BackPolicy.shellRoots) {
      router.go(root);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await _pressBack(tester);
      expect(find.text('Press back again to exit'), findsOneWidget);
      expect(find.text(root), findsOneWidget);
      expect(exits, isEmpty);
    }
  });

  testWidgets('a second back within 2 seconds exits, then the timer resets',
      (tester) async {
    final exits = await _mockExit();
    addTearDown(() => _clearExitMock());
    var now = DateTime(2026, 12, 8, 12);
    await tester.pumpWidget(_harness(
      initial: RoutePaths.home,
      now: () => now,
    ));
    await tester.pump();
    await _pressBack(tester);
    expect(exits, isEmpty);
    await _pressBack(tester);
    expect(exits, ['SystemNavigator.pop']);

    exits.clear();
    now = now.add(const Duration(seconds: 3));
    await _pressBack(tester);
    expect(exits, isEmpty);
    expect(find.text('Press back again to exit'), findsOneWidget);
    expect(find.text(RoutePaths.home), findsOneWidget);
  });

  testWidgets('inner screens pop to the previous route and keep form text',
      (tester) async {
    final exits = await _mockExit();
    addTearDown(() => _clearExitMock());
    final router = GoRouter(
      initialLocation: RoutePaths.requests,
      routes: [
        GoRoute(
          path: RoutePaths.requests,
          builder: (context, state) => const _RequestsPage(),
          routes: [
            GoRoute(
              path: 'new',
              builder: (context, state) =>
                  const BackNavigation(child: Text('request-form')),
            ),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(_scope(_routerApp(router)));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Milk');
    await tester.tap(find.text('Open form'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('request-form'), findsOneWidget);

    await _pressBack(tester);
    expect(find.text('request-form'), findsNothing);
    expect(find.text('Milk'), findsOneWidget);
    expect(exits, isEmpty);
  });

  testWidgets('an inner route with no stack returns to its parent', (tester) async {
    final exits = await _mockExit();
    addTearDown(() => _clearExitMock());
    await tester.pumpWidget(_harness(initial: RoutePaths.scanPreview));
    await tester.pump();
    await _pressBack(tester);
    expect(find.text(RoutePaths.scan), findsOneWidget);
    expect(exits, isEmpty);
  });

  testWidgets('sign in, sign up, and forgot password return to the previous gate',
      (tester) async {
    final exits = await _mockExit();
    addTearDown(() => _clearExitMock());
    await tester.pumpWidget(_harness(initial: RoutePaths.welcome));
    await tester.pump();

    await tester.tap(find.text('Open sign in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await _pressBack(tester);
    expect(find.text('Open sign in'), findsOneWidget);

    await tester.tap(find.text('Open sign up'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await _pressBack(tester);
    expect(find.text('Open sign up'), findsOneWidget);

    await tester.tap(find.text('Open sign in'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Open forgot'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await _pressBack(tester);
    expect(find.text('Open forgot'), findsOneWidget);
    expect(exits, isEmpty);
  });

  testWidgets('family setup, continue as, and member PIN do not open the dashboard',
      (tester) async {
    final exits = await _mockExit();
    addTearDown(() => _clearExitMock());
    await tester.pumpWidget(_harness(initial: RoutePaths.familySetup));
    await tester.pump();
    await tester.tap(find.text('Open create'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await _pressBack(tester);
    expect(find.text('Open create'), findsOneWidget);

    await _pressBack(tester);
    expect(find.text('Press back again to exit'), findsOneWidget);
    expect(find.text(RoutePaths.home), findsNothing);

    await tester.pumpWidget(_harness(initial: RoutePaths.continueAs));
    await tester.pump();
    await tester.tap(find.text('Open pin'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await _pressBack(tester);
    expect(find.text('Open pin'), findsOneWidget);
    expect(find.text(RoutePaths.home), findsNothing);
    expect(exits, isEmpty);
  });

  testWidgets('the signed-in app keeps dashboard, sign-in, and PIN back behaviour',
      (tester) async {
    tester.view.physicalSize = const Size(430, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final exits = await _mockExit();
    addTearDown(() => _clearExitMock());
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
        authSplashDelayProvider.overrideWithValue(Duration.zero),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: _routerApp(container.read(routerProvider)),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await _pressBack(tester);
    expect(find.text('Press back again to exit'), findsOneWidget);
    expect(find.byKey(const Key('welcome-sign-in')), findsOneWidget);
    expect(exits, isEmpty);

    await tester.tap(find.byKey(const Key('welcome-sign-in')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await _pressBack(tester);
    expect(find.byKey(const Key('welcome-sign-in')), findsOneWidget);

    await tester.tap(find.byKey(const Key('welcome-sign-up')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await _pressBack(tester);
    expect(find.byKey(const Key('welcome-sign-up')), findsOneWidget);

    await tester.tap(find.byKey(const Key('welcome-sign-in')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.enterText(find.byKey(SignInScreen.emailKey), MockAccess.demoEmail);
    await tester.enterText(
      find.byKey(SignInScreen.passwordKey),
      MockAccess.demoPassword,
    );
    await tester.tap(find.byKey(SignInScreen.submitKey));
    final started = DateTime.now();
    final members = find.text('Continue as');
    while (members.evaluate().isEmpty &&
        DateTime.now().difference(started) < const Duration(minutes: 2)) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
    }
    expect(find.text('Continue as'), findsOneWidget);

    await _pressBack(tester);
    expect(find.text('Continue as'), findsOneWidget);
    expect(find.text('Press back again to exit'), findsOneWidget);
    expect(exits, isEmpty);

    await tester.tap(find.text('Amina Qureshi'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byKey(MemberPinScreen.pinKey), findsOneWidget);
    await _pressBack(tester);
    expect(find.text('Continue as'), findsOneWidget);
    expect(find.byKey(MemberPinScreen.pinKey), findsNothing);

    await tester.tap(find.text('Amina Qureshi'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.enterText(find.byKey(MemberPinScreen.pinKey), MockAccess.aminaPin);
    await tester.tap(find.byKey(MemberPinScreen.submitKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Continue as'), findsNothing);

    await _pressBack(tester);
    expect(find.text('Press back again to exit'), findsWidgets);
    expect(exits, isEmpty);
    await tester.tap(find.text('Plan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await _pressBack(tester);
    expect(find.text('Plan'), findsWidgets);
    expect(exits, isEmpty);
    await tester.tap(find.text('Approvals'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await _pressBack(tester);
    expect(find.text('Approvals'), findsWidgets);
    await tester.tap(find.text('Requests'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await _pressBack(tester);
    expect(find.text('Requests'), findsWidgets);
    await tester.tap(find.text('More'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await _pressBack(tester);
    expect(find.text('More'), findsWidgets);
    expect(exits, isEmpty);
  });
}

Widget _scope(Widget child) {
  return ProviderScope(child: child);
}

GoRouter _router({String initial = RoutePaths.home, DateTime Function()? now}) {
  return GoRouter(
    initialLocation: initial,
    routes: [
      GoRoute(
        path: RoutePaths.welcome,
        builder: (context, state) => BackNavigation(
          now: now,
          child: Column(
            children: [
              TextButton(
                onPressed: () => context.push(RoutePaths.signIn),
                child: const Text('Open sign in'),
              ),
              TextButton(
                onPressed: () => context.push(RoutePaths.signUp),
                child: const Text('Open sign up'),
              ),
            ],
          ),
        ),
      ),
      GoRoute(
        path: RoutePaths.signIn,
        builder: (context, state) => BackNavigation(
          now: now,
          child: TextButton(
            onPressed: () => context.push(RoutePaths.forgotPassword),
            child: const Text('Open forgot'),
          ),
        ),
      ),
      GoRoute(
        path: RoutePaths.signUp,
        builder: (context, state) =>
            BackNavigation(now: now, child: const Text('sign-up')),
      ),
      GoRoute(
        path: RoutePaths.forgotPassword,
        builder: (context, state) =>
            BackNavigation(now: now, child: const Text('forgot')),
      ),
      GoRoute(
        path: RoutePaths.familySetup,
        builder: (context, state) => BackNavigation(
          now: now,
          child: TextButton(
            onPressed: () => context.push(RoutePaths.createFamily),
            child: const Text('Open create'),
          ),
        ),
        routes: [
          GoRoute(
            path: 'create',
            builder: (context, state) =>
                BackNavigation(now: now, child: const Text('create-family')),
          ),
        ],
      ),
      GoRoute(
        path: RoutePaths.continueAs,
        builder: (context, state) => BackNavigation(
          now: now,
          child: TextButton(
            onPressed: () => context.push('${RoutePaths.continueAs}/amina'),
            child: const Text('Open pin'),
          ),
        ),
        routes: [
          GoRoute(
            path: ':memberId',
            builder: (context, state) =>
                BackNavigation(now: now, child: const Text('pin')),
          ),
        ],
      ),
      GoRoute(
        path: RoutePaths.home,
        builder: (context, state) =>
            BackNavigation(now: now, child: Text(RoutePaths.home)),
      ),
      GoRoute(
        path: RoutePaths.salary,
        builder: (context, state) =>
            BackNavigation(now: now, child: Text(RoutePaths.salary)),
      ),
      GoRoute(
        path: RoutePaths.approvals,
        builder: (context, state) =>
            BackNavigation(now: now, child: Text(RoutePaths.approvals)),
      ),
      GoRoute(
        path: RoutePaths.requests,
        builder: (context, state) =>
            BackNavigation(now: now, child: Text(RoutePaths.requests)),
      ),
      GoRoute(
        path: RoutePaths.inventory,
        builder: (context, state) =>
            BackNavigation(now: now, child: Text(RoutePaths.inventory)),
      ),
      GoRoute(
        path: RoutePaths.scan,
        builder: (context, state) =>
            BackNavigation(now: now, child: Text(RoutePaths.scan)),
        routes: [
          GoRoute(
            path: 'preview',
            builder: (context, state) =>
                BackNavigation(now: now, child: const Text('preview')),
          ),
        ],
      ),
      GoRoute(
        path: RoutePaths.more,
        builder: (context, state) =>
            BackNavigation(now: now, child: Text(RoutePaths.more)),
      ),
    ],
  );
}

Widget _harness({
  required String initial,
  DateTime Function()? now,
}) {
  return _scope(_routerApp(_router(initial: initial, now: now)));
}

Widget _routerApp(GoRouter router) {
  return MaterialApp.router(
    routerConfig: router,
    builder: (context, child) => Scaffold(body: child),
  );
}

class _RequestsPage extends StatefulWidget {
  const _RequestsPage();

  @override
  State<_RequestsPage> createState() => _RequestsPageState();
}

class _RequestsPageState extends State<_RequestsPage> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BackNavigation(
      child: Column(
        children: [
          TextField(controller: _note),
          TextButton(
            onPressed: () => context.push(RoutePaths.requestNew),
            child: const Text('Open form'),
          ),
        ],
      ),
    );
  }
}

Future<void> _pressBack(WidgetTester tester) async {
  final handled = await tester.binding.handlePopRoute();
  expect(handled, isTrue);
  await tester.pump();
  await tester.pump();
}

Future<List<String>> _mockExit() async {
  final exits = <String>[];
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, (call) async {
    if (call.method == 'SystemNavigator.pop') exits.add(call.method);
    return null;
  });
  return exits;
}

void _clearExitMock() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, null);
}
