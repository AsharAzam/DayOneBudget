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

class FamilySetupScreen extends ConsumerWidget {
  const FamilySetupScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    return AuthScaffold(
      title: strings.letsSetUpHousehold,
      subtitle: strings.householdSetupSubtitle,
      child: Column(
        children: [
          PrimaryButton(
            key: const Key('choose-create-family'),
            label: strings.createFamily,
            onPressed: () => context.push(RoutePaths.createFamily),
          ),
          const SizedBox(height: 12),
          SecondaryButton(
            key: const Key('choose-join-family'),
            label: strings.joinFamily,
            onPressed: () => context.push(RoutePaths.joinFamily),
          ),
        ],
      ),
    );
  }
}

class CreateFamilyScreen extends ConsumerStatefulWidget {
  const CreateFamilyScreen({super.key});

  static const nameKey = Key('family-name');
  static const pinKey = Key('family-pin');
  static const submitKey = Key('family-create');
  static const countryKey = Key('family-country');
  static const currencyKey = Key('family-currency');

  @override
  ConsumerState<CreateFamilyScreen> createState() => _CreateFamilyScreenState();
}

class _CreateFamilyScreenState extends ConsumerState<CreateFamilyScreen> {
  final _name = TextEditingController();
  final _pin = TextEditingController();
  var _country = 'Pakistan';
  var _loading = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).createFamily(
            familyName: _name.text,
            founderPin: _pin.text.trim(),
            country: _country,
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
      title: strings.letsSetUpHousehold,
      subtitle: strings.householdSetupSubtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OnboardingProgress(step: 1, label: strings.onboardingStep(1, 3)),
          const SizedBox(height: 16),
          AppTextField(
            key: CreateFamilyScreen.nameKey,
            controller: _name,
            label: strings.familyName,
            hint: 'Azam Family',
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            key: CreateFamilyScreen.countryKey,
            initialValue: _country,
            decoration: InputDecoration(labelText: strings.country),
            items: const [
              DropdownMenuItem(value: 'Pakistan', child: Text('Pakistan')),
            ],
            onChanged: _loading
                ? null
                : (value) => setState(() => _country = value ?? 'Pakistan'),
          ),
          const SizedBox(height: 12),
          InputDecorator(
            key: CreateFamilyScreen.currencyKey,
            decoration: InputDecoration(labelText: strings.householdCurrency),
            child: Text(strings.currencyPkr),
          ),
          const SizedBox(height: 12),
          AppTextField(
            key: CreateFamilyScreen.pinKey,
            controller: _pin,
            label: strings.yourPin,
            keyboardType: TextInputType.number,
          ),
          AuthErrorText(_error),
          const SizedBox(height: 16),
          PrimaryButton(
            key: CreateFamilyScreen.submitKey,
            label: strings.createHousehold,
            loading: _loading,
            onPressed: _create,
          ),
          const SizedBox(height: 12),
          SecondaryButton(
            label: strings.joinFamily,
            onPressed: _loading ? null : () => context.push(RoutePaths.joinFamily),
          ),
        ],
      ),
    );
  }
}

class OnboardingProgress extends StatelessWidget {
  const OnboardingProgress({required this.step, required this.label, super.key});

  final int step;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        Row(
          children: [
            for (var index = 1; index <= 3; index++) ...[
              Expanded(
                child: Container(
                  height: 6,
                  decoration: BoxDecoration(
                    color: index <= step ? AppColors.emerald : AppColors.line,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              if (index < 3) const SizedBox(width: 6),
            ],
          ],
        ),
      ],
    );
  }
}

class InviteFamilyScreen extends ConsumerStatefulWidget {
  const InviteFamilyScreen({super.key});

  static const inviteKey = Key('family-invite-email');
  static const inviteButtonKey = Key('family-invite-send');
  static const continueKey = Key('family-invite-continue');

  @override
  ConsumerState<InviteFamilyScreen> createState() => _InviteFamilyScreenState();
}

class _InviteFamilyScreenState extends ConsumerState<InviteFamilyScreen> {
  final _invite = TextEditingController();
  String? _error;
  String? _inviteMessage;
  var _loading = false;

  @override
  void dispose() {
    _invite.dispose();
    super.dispose();
  }

  Future<void> _inviteMember() async {
    setState(() => _error = null);
    try {
      await ref.read(authControllerProvider.notifier).inviteMember(_invite.text);
      setState(() => _inviteMessage = ref.read(stringsProvider).inviteSent);
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  Future<void> _continue() async {
    if (_loading) return;
    setState(() => _loading = true);
    final family = ref.read(authControllerProvider).family;
    try {
      await ref.read(authControllerProvider.notifier).updateOnboarding(
            stage: OnboardingStage.complete,
            salaryConfigured: family?.salaryConfigured ?? false,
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
    final family = ref.watch(authControllerProvider).family;
    final code = ref.watch(authControllerProvider).mockCode;
    return AuthScaffold(
      title: strings.inviteFamilyTitle,
      subtitle: strings.inviteFamilySubtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OnboardingProgress(step: 3, label: strings.onboardingStep(3, 3)),
          const SizedBox(height: 16),
          if (family != null) ...[
            Text(family.name, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(strings.demoCode(code ?? family.inviteCode),
                style: Theme.of(context).textTheme.bodySmall),
          ],
          const SizedBox(height: 16),
          AppTextField(
            key: InviteFamilyScreen.inviteKey,
            controller: _invite,
            label: strings.inviteEmail,
            keyboardType: TextInputType.emailAddress,
          ),
          AuthErrorText(_error),
          if (_inviteMessage != null)
            Text(_inviteMessage!,
                style: const TextStyle(color: AppColors.emeraldDark)),
          const SizedBox(height: 12),
          SecondaryButton(
            key: InviteFamilyScreen.inviteButtonKey,
            label: strings.sendInvite,
            onPressed: _inviteMember,
          ),
          const SizedBox(height: 12),
          PrimaryButton(
            key: InviteFamilyScreen.continueKey,
            label: strings.continueLabel,
            loading: _loading,
            onPressed: _continue,
          ),
        ],
      ),
    );
  }
}

class JoinFamilyScreen extends ConsumerStatefulWidget {
  const JoinFamilyScreen({super.key});

  static const codeKey = Key('join-code');
  static const submitKey = Key('join-submit');

  @override
  ConsumerState<JoinFamilyScreen> createState() => _JoinFamilyScreenState();
}

class _JoinFamilyScreenState extends ConsumerState<JoinFamilyScreen> {
  final _code = TextEditingController();
  var _loading = false;
  String? _error;
  FamilySession? _preview;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final preview = await ref
          .read(authControllerProvider.notifier)
          .previewFamily(_code.text);
      if (mounted) setState(() => _preview = preview);
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _join() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).joinFamily(_code.text);
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final preview = _preview;
    return AuthScaffold(
      title: strings.joinFamily,
      subtitle: strings.sharedHouseholdNote,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppTextField(
            key: JoinFamilyScreen.codeKey,
            controller: _code,
            label: strings.inviteCode,
          ),
          AuthErrorText(_error),
          const SizedBox(height: 16),
          if (preview == null)
            PrimaryButton(
              key: JoinFamilyScreen.submitKey,
              label: strings.joinFamily,
              loading: _loading,
              onPressed: _lookup,
            )
          else ...[
            Text(strings.joiningHousehold,
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(preview.name, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            PrimaryButton(
              key: const Key('join-confirm'),
              label: strings.confirmJoin,
              loading: _loading,
              onPressed: _join,
            ),
          ],
        ],
      ),
    );
  }
}
