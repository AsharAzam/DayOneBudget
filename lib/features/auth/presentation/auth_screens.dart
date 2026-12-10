import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/core/widgets/secondary_button.dart';
import 'package:day_one_budget/features/auth/domain/auth_models.dart';
import 'package:day_one_budget/features/auth/presentation/auth_controller.dart';
import 'package:day_one_budget/features/auth/presentation/auth_scaffold.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.navyDeep, AppColors.navy],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.account_balance_wallet_rounded,
                color: Colors.white, size: 48),
            SizedBox(height: 16),
            Text(
              'Day One Budget',
              style: TextStyle(
                color: Colors.white,
                fontSize: 28,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.navyDeep, AppColors.navy],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.appName,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 12),
              Text(
                strings.welcomeTitle,
                style: Theme.of(context)
                    .textTheme
                    .headlineMedium
                    ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              Text(
                strings.welcomeBody,
                style: Theme.of(context)
                    .textTheme
                    .bodyLarge
                    ?.copyWith(color: Colors.white70),
              ),
              const Spacer(),
              PrimaryButton(
                key: const Key('welcome-sign-in'),
                label: strings.signIn,
                onPressed: () => context.push(RoutePaths.signIn),
              ),
              const SizedBox(height: 12),
              SecondaryButton(
                key: const Key('welcome-sign-up'),
                label: strings.signUp,
                onPressed: () => context.push(RoutePaths.signUp),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  static const emailKey = Key('signin-email');
  static const passwordKey = Key('signin-password');
  static const submitKey = Key('signin-submit');

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  late final TextEditingController _email;
  final _password = TextEditingController();
  var _remember = true;
  var _obscure = true;
  var _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(
      text: ref.read(authControllerProvider).rememberedEmail ?? '',
    );
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final strings = ref.read(stringsProvider);
    if (!_email.text.contains('@') || !_email.text.contains('.')) {
      setState(() => _error = strings.invalidEmail);
      return;
    }
    if (_password.text.isEmpty) {
      setState(() => _error = strings.requiredField);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).signIn(
            LoginRequest(email: _email.text, password: _password.text),
            rememberEmail: _remember,
          );
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final mock = ref.watch(appConfigProvider).useMockData;
    return AuthScaffold(
      title: strings.signIn,
      subtitle: strings.tagline,
      footer: TextButton(
        onPressed: () => context.push(RoutePaths.signUp),
        child: Text(strings.needAccount),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppTextField(
            key: SignInScreen.emailKey,
            controller: _email,
            label: strings.email,
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 12),
          AppTextField(
            key: SignInScreen.passwordKey,
            controller: _password,
            label: strings.password,
            obscureText: _obscure,
            suffixIcon: IconButton(
              onPressed: () => setState(() => _obscure = !_obscure),
              icon: Icon(_obscure
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined),
            ),
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _remember,
            activeColor: AppColors.emerald,
            title: Text(strings.rememberEmail),
            controlAffinity: ListTileControlAffinity.leading,
            onChanged: (value) => setState(() => _remember = value ?? false),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              key: const Key('signin-forgot'),
              onPressed: () => context.push(RoutePaths.forgotPassword),
              child: Text(strings.forgotPassword),
            ),
          ),
          if (mock)
            Text(strings.demoAccess,
                style: Theme.of(context).textTheme.bodySmall),
          AuthErrorText(_error),
          const SizedBox(height: 12),
          PrimaryButton(
            key: SignInScreen.submitKey,
            label: strings.signIn,
            loading: _loading,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  static const nameKey = Key('signup-name');
  static const emailKey = Key('signup-email');
  static const passwordKey = Key('signup-password');
  static const confirmKey = Key('signup-confirm');
  static const termsKey = Key('signup-terms');
  static const submitKey = Key('signup-submit');

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  var _obscure = true;
  var _terms = false;
  var _loading = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final strings = ref.read(stringsProvider);
    if (_name.text.trim().length < 2 ||
        !_email.text.contains('@') ||
        !_email.text.contains('.')) {
      setState(() => _error = _name.text.trim().length < 2
          ? strings.requiredField
          : strings.invalidEmail);
      return;
    }
    if (_password.text.length < 8 ||
        !RegExp(r'[A-Za-z]').hasMatch(_password.text) ||
        !RegExp(r'\d').hasMatch(_password.text)) {
      setState(() => _error = strings.passwordRule);
      return;
    }
    if (_password.text != _confirm.text) {
      setState(() => _error = strings.passwordMismatch);
      return;
    }
    if (!_terms) {
      setState(() => _error = strings.termsRequired);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).register(
            RegisterRequest(
              fullName: _name.text,
              email: _email.text,
              password: _password.text,
              acceptedTerms: _terms,
            ),
          );
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    return AuthScaffold(
      title: strings.signUp,
      subtitle: strings.welcomeBody,
      footer: TextButton(
        onPressed: () => context.push(RoutePaths.signIn),
        child: Text(strings.haveAccount),
      ),
      child: Column(
        children: [
          AppTextField(
              key: SignUpScreen.nameKey,
              controller: _name,
              label: strings.fullName),
          const SizedBox(height: 12),
          AppTextField(
            key: SignUpScreen.emailKey,
            controller: _email,
            label: strings.email,
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 12),
          AppTextField(
            key: SignUpScreen.passwordKey,
            controller: _password,
            label: strings.password,
            obscureText: _obscure,
            suffixIcon: IconButton(
              key: const Key('signup-visibility'),
              onPressed: () => setState(() => _obscure = !_obscure),
              icon: Icon(_obscure
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined),
            ),
          ),
          const SizedBox(height: 12),
          AppTextField(
            key: SignUpScreen.confirmKey,
            controller: _confirm,
            label: strings.confirmPassword,
            obscureText: _obscure,
          ),
          CheckboxListTile(
            key: SignUpScreen.termsKey,
            contentPadding: EdgeInsets.zero,
            value: _terms,
            activeColor: AppColors.emerald,
            title: Text(strings.acceptTerms),
            controlAffinity: ListTileControlAffinity.leading,
            onChanged: (value) => setState(() => _terms = value ?? false),
          ),
          AuthErrorText(_error),
          const SizedBox(height: 8),
          PrimaryButton(
            key: SignUpScreen.submitKey,
            label: strings.signUp,
            loading: _loading,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  static const emailKey = Key('forgot-email');
  static const codeKey = Key('forgot-code');
  static const passwordKey = Key('forgot-password');
  static const submitKey = Key('forgot-submit');

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _email = TextEditingController();
  final _code = TextEditingController();
  final _password = TextEditingController();
  String? _mockCode;
  var _sent = false;
  var _loading = false;
  String? _error;
  String? _done;

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final strings = ref.read(stringsProvider);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (!_sent) {
        final code = await ref
            .read(authControllerProvider.notifier)
            .requestPasswordReset(_email.text);
        setState(() {
          _sent = true;
          _mockCode = code;
          _done = strings.resetSent;
        });
      } else {
        await ref.read(authControllerProvider.notifier).resetPassword(
              email: _email.text,
              code: _code.text.trim(),
              newPassword: _password.text,
            );
        if (mounted) context.go(RoutePaths.signIn);
      }
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    return AuthScaffold(
      title: strings.resetPassword,
      subtitle: strings.resetSent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppTextField(
            key: ForgotPasswordScreen.emailKey,
            controller: _email,
            label: strings.email,
            keyboardType: TextInputType.emailAddress,
          ),
          if (_sent) ...[
            const SizedBox(height: 12),
            if (_mockCode != null)
              Text(strings.demoCode(_mockCode!),
                  style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            AppTextField(
              key: ForgotPasswordScreen.codeKey,
              controller: _code,
              label: strings.verificationCode,
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 12),
            AppTextField(
              key: ForgotPasswordScreen.passwordKey,
              controller: _password,
              label: strings.newPassword,
              obscureText: true,
            ),
          ],
          if (_done != null) ...[
            const SizedBox(height: 12),
            Text(_done!, style: Theme.of(context).textTheme.bodySmall),
          ],
          AuthErrorText(_error),
          const SizedBox(height: 16),
          PrimaryButton(
            key: ForgotPasswordScreen.submitKey,
            label: _sent ? strings.save : strings.continueLabel,
            loading: _loading,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}

class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  static const codeKey = Key('verify-code');
  static const submitKey = Key('verify-submit');

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  final _code = TextEditingController();
  var _loading = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).verifyEmail(_code.text.trim());
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final mockCode = ref.watch(authControllerProvider).mockCode;
    return AuthScaffold(
      title: strings.verifyEmail,
      subtitle: strings.verifyEmailBody,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (mockCode != null)
            Text(strings.demoCode(mockCode),
                style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          AppTextField(
            key: VerifyEmailScreen.codeKey,
            controller: _code,
            label: strings.verificationCode,
            keyboardType: TextInputType.number,
          ),
          AuthErrorText(_error),
          const SizedBox(height: 16),
          PrimaryButton(
            key: VerifyEmailScreen.submitKey,
            label: strings.continueLabel,
            loading: _loading,
            onPressed: _submit,
          ),
        ],
      ),
    );
  }
}
