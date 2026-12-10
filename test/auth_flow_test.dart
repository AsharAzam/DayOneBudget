import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/app_router.dart';
import 'package:day_one_budget/core/storage/token_store.dart';
import 'package:day_one_budget/features/auth/domain/auth_models.dart';
import 'package:day_one_budget/features/auth/domain/mock_access.dart';
import 'package:day_one_budget/features/auth/presentation/auth_controller.dart';
import 'package:day_one_budget/features/auth/presentation/auth_screens.dart';
import 'package:day_one_budget/features/auth/presentation/family_screens.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_setup_screen.dart';
import 'package:day_one_budget/features/session/presentation/member_pin_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('sign up rejects an empty form, a mismatch, and missing terms',
      (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: SignUpScreen()),
      ),
    );

    await tester.tap(find.byKey(SignUpScreen.submitKey));
    await tester.pump();
    expect(find.text('This field is required'), findsOneWidget);

    await tester.enterText(find.byKey(SignUpScreen.nameKey), 'Sana Khan');
    await tester.enterText(find.byKey(SignUpScreen.emailKey), 'sana@example.com');
    await tester.enterText(find.byKey(SignUpScreen.passwordKey), 'House1234');
    await tester.enterText(find.byKey(SignUpScreen.confirmKey), 'House9999');
    await tester.tap(find.byKey(SignUpScreen.termsKey));
    await tester.tap(find.byKey(SignUpScreen.submitKey));
    await tester.pump();
    expect(find.text('Passwords do not match.'), findsOneWidget);

    await tester.enterText(find.byKey(SignUpScreen.confirmKey), 'House1234');
    await tester.tap(find.byKey(SignUpScreen.termsKey));
    await tester.tap(find.byKey(SignUpScreen.submitKey));
    await tester.pump();
    expect(find.text('Accept the terms to continue.'), findsOneWidget);

    final field = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(SignUpScreen.passwordKey),
        matching: find.byType(TextField),
      ),
    );
    expect(field.obscureText, isTrue);
    await tester.tap(find.byKey(const Key('signup-visibility')));
    await tester.pump();
    expect(
      tester
          .widget<TextField>(
            find.descendant(
              of: find.byKey(SignUpScreen.passwordKey),
              matching: find.byType(TextField),
            ),
          )
          .obscureText,
      isFalse,
    );
  });

  testWidgets('registration reaches a family and a member PIN', (tester) async {
    tester.view.physicalSize = const Size(430, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = _container();
    addTearDown(container.dispose);
    await _openApp(tester, container);

    await tester.tap(find.byKey(const Key('welcome-sign-up')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.enterText(find.byKey(SignUpScreen.nameKey), 'Sana Khan');
    await tester.enterText(find.byKey(SignUpScreen.emailKey), 'sana@example.com');
    await tester.enterText(find.byKey(SignUpScreen.passwordKey), 'House1234');
    await tester.enterText(find.byKey(SignUpScreen.confirmKey), 'House1234');
    await tester.tap(find.byKey(SignUpScreen.termsKey));
    await tester.tap(find.byKey(SignUpScreen.submitKey));
    await _waitFor(tester, find.textContaining('Demo code:'));

    final code = container.read(authControllerProvider).mockCode!;
    expect(find.text('Demo code: $code'), findsOneWidget);
    await tester.enterText(find.byKey(VerifyEmailScreen.codeKey), code);
    await tester.tap(find.byKey(VerifyEmailScreen.submitKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.tap(find.byKey(const Key('choose-create-family')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.enterText(find.byKey(CreateFamilyScreen.nameKey), 'Khan House');
    await tester.enterText(find.byKey(CreateFamilyScreen.pinKey), '2468');
    await tester.ensureVisible(find.byKey(CreateFamilyScreen.submitKey));
    await tester.tap(find.byKey(CreateFamilyScreen.submitKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Amina Qureshi'), findsNothing);
    expect(find.text('Set Up Your Household Income'), findsOneWidget);
    expect(find.text('Rs 250,000'), findsNothing);
    await tester.ensureVisible(find.byKey(SalarySetupScreen.skipKey));
    await tester.tap(find.byKey(SalarySetupScreen.skipKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Continue'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Sana Khan'), findsOneWidget);
    expect(find.text('Amina Qureshi'), findsNothing);
    await tester.tap(find.text('Sana Khan'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.enterText(find.byKey(MemberPinScreen.pinKey), '0000');
    await tester.tap(find.byKey(MemberPinScreen.submitKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('That PIN does not match.'), findsOneWidget);

    await tester.enterText(find.byKey(MemberPinScreen.pinKey), '2468');
    await tester.tap(find.byKey(MemberPinScreen.submitKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Continue as'), findsNothing);
    expect(find.text('Sana Khan'), findsOneWidget);
    expect(await container.read(tokenStoreProvider).readToken(), isNot(contains('mock.')));
  });

  testWidgets('demo sign in lists only the household and checks the PIN',
      (tester) async {
    tester.view.physicalSize = const Size(430, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = _container();
    addTearDown(container.dispose);
    await _openApp(tester, container);

    await tester.tap(find.byKey(const Key('welcome-sign-in')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.enterText(
      find.byKey(SignInScreen.emailKey),
      MockAccess.demoEmail,
    );
    await tester.enterText(
      find.byKey(SignInScreen.passwordKey),
      MockAccess.demoPassword,
    );
    await tester.tap(find.byKey(SignInScreen.submitKey));
    await _waitFor(tester, find.text('Amina Qureshi'));

    expect(find.text('Amina Qureshi'), findsOneWidget);
    expect(find.text('Omar Qureshi'), findsOneWidget);
    expect(find.text('Hira Qureshi'), findsOneWidget);
    expect(find.text('Zayn Qureshi'), findsOneWidget);

    await tester.tap(find.text('Hira Qureshi'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.enterText(find.byKey(MemberPinScreen.pinKey), MockAccess.hiraPin);
    await tester.tap(find.byKey(MemberPinScreen.submitKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Hira Qureshi'), findsOneWidget);
    expect(find.text('Continue as'), findsNothing);
  });

  testWidgets('forgot password resets the mock account', (tester) async {
    tester.view.physicalSize = const Size(430, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final container = _container();
    addTearDown(container.dispose);
    await _openApp(tester, container);

    await tester.tap(find.byKey(const Key('welcome-sign-in')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const Key('signin-forgot')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    await tester.enterText(
      find.byKey(ForgotPasswordScreen.emailKey),
      MockAccess.demoEmail,
    );
    await tester.tap(find.byKey(ForgotPasswordScreen.submitKey));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final codeText =
        tester.widget<Text>(find.textContaining('Demo code:')).data!;
    final code = codeText.split(': ').last;
    await tester.enterText(find.byKey(ForgotPasswordScreen.codeKey), code);
    await tester.enterText(
      find.byKey(ForgotPasswordScreen.passwordKey),
      'House2468',
    );
    await tester.tap(find.byKey(ForgotPasswordScreen.submitKey));
    await _waitFor(tester, find.byKey(SignInScreen.emailKey));

    await tester.enterText(
      find.byKey(SignInScreen.emailKey),
      MockAccess.demoEmail,
    );
    await tester.enterText(find.byKey(SignInScreen.passwordKey), 'House2468');
    await tester.tap(find.byKey(SignInScreen.submitKey));
    await _waitFor(tester, find.text('Continue as'));
    expect(find.text('Continue as'), findsOneWidget);
  });

  test('remembered email stays after the account token is cleared', () async {
    final tokens = MemoryTokenStore();
    final container = ProviderContainer(
      overrides: [
        tokenStoreProvider.overrideWithValue(tokens),
        authSplashDelayProvider.overrideWithValue(Duration.zero),
      ],
    );
    addTearDown(container.dispose);
    container.read(authControllerProvider);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(container.read(authControllerProvider).status, AuthStatus.signedOut);
    await container.read(authControllerProvider.notifier).signIn(
          const LoginRequest(
            email: MockAccess.demoEmail,
            password: MockAccess.demoPassword,
          ),
          rememberEmail: true,
        );
    final token = await tokens.readToken();
    expect(token, startsWith('fbai.'));
    expect(token, isNot(contains(MockAccess.demoPassword)));
    await container.read(authControllerProvider.notifier).signOut();
    expect(await tokens.readToken(), isNull);
    expect(await tokens.readRememberedEmail(), MockAccess.demoEmail);
    expect(
      container.read(authControllerProvider).rememberedEmail,
      MockAccess.demoEmail,
    );
  });
}

Future<void> _waitFor(WidgetTester tester, Finder finder) async {
  final started = DateTime.now();
  while (finder.evaluate().isEmpty) {
    if (DateTime.now().difference(started) > const Duration(minutes: 2)) {
      break;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
  }
}

ProviderContainer _container() {
  return ProviderContainer(
    overrides: [
      tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
      authSplashDelayProvider.overrideWithValue(Duration.zero),
    ],
  );
}

Future<void> _openApp(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(routerConfig: container.read(routerProvider)),
    ),
  );
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  expect(find.byKey(const Key('welcome-sign-in')), findsOneWidget);
}
