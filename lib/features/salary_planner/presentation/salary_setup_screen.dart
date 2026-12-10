import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/core/widgets/secondary_button.dart';
import 'package:day_one_budget/features/auth/domain/auth_models.dart';
import 'package:day_one_budget/features/auth/presentation/auth_scaffold.dart';
import 'package:day_one_budget/features/auth/presentation/family_screens.dart';
import 'package:day_one_budget/features/auth/presentation/auth_controller.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class SalarySetupScreen extends ConsumerStatefulWidget {
  const SalarySetupScreen({super.key});

  static const amountKey = Key('salary-setup-amount');
  static const dayKey = Key('salary-setup-day');
  static const saveKey = Key('salary-setup-save');
  static const skipKey = Key('salary-setup-skip');

  @override
  ConsumerState<SalarySetupScreen> createState() => _SalarySetupScreenState();
}

class _SalarySetupScreenState extends ConsumerState<SalarySetupScreen> {
  final _amount = TextEditingController();
  int? _day;
  var _saving = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final strings = ref.read(stringsProvider);
    final auth = ref.read(authControllerProvider);
    final family = auth.family;
    final user = auth.user;
    if (family == null || user == null) return;
    final raw = _amount.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = strings.amountRequired);
      return;
    }
    final amount = wholeRupees(raw);
    if (amount == null || amount <= 0) {
      setState(() => _error = strings.amountInvalid);
      return;
    }
    final day = _day;
    if (day == null || day < 1 || day > 31) {
      setState(() => _error = strings.salaryDayRequired);
      return;
    }
    _saving = true;
    setState(() => _error = null);
    try {
      await ref.read(salarySettingsRepositoryProvider).saveExpectedSalary(
            householdId: family.householdId,
            memberId: user.id,
            amount: amount,
            salaryDay: day,
          );
      ref.read(householdEpochProvider.notifier).bump();
      await ref.read(authControllerProvider.notifier).updateOnboarding(
            stage: OnboardingStage.invite,
            salaryConfigured: true,
          );
    } on AppException catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.message;
        });
      }
    }
  }

  Future<void> _skip() async {
    if (_saving) return;
    _saving = true;
    setState(() => _error = null);
    try {
      await ref.read(authControllerProvider.notifier).updateOnboarding(
            stage: OnboardingStage.invite,
            salaryConfigured: false,
          );
    } on AppException catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final auth = ref.watch(authControllerProvider);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return AuthScaffold(
      title: strings.salarySetupTitle,
      subtitle: strings.salarySetupSubtitle,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            OnboardingProgress(step: 2, label: strings.onboardingStep(2, 3)),
            const SizedBox(height: 16),
            Text(strings.earnerName, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(
              auth.user?.fullName ?? '',
              key: const Key('salary-setup-earner'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 14),
            AppTextField(
              key: SalarySetupScreen.amountKey,
              controller: _amount,
              label: strings.expectedMonthlySalary,
              keyboardType: TextInputType.number,
              prefixText: 'Rs ',
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<int>(
              key: SalarySetupScreen.dayKey,
              initialValue: _day,
              decoration: InputDecoration(labelText: strings.salaryDayLabel),
              items: [
                for (var day = 1; day <= 31; day++)
                  DropdownMenuItem(value: day, child: Text('$day')),
              ],
              onChanged: _saving ? null : (value) => setState(() => _day = value),
            ),
            const SizedBox(height: 8),
            Text(strings.salaryDayHelp,
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 14),
            Text(strings.salaryCurrency,
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(strings.currencyPkr,
                style: Theme.of(context).textTheme.titleMedium),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.danger)),
            ],
            const SizedBox(height: 18),
            PrimaryButton(
              key: SalarySetupScreen.saveKey,
              label: strings.saveSalarySetup,
              loading: _saving,
              onPressed: _save,
            ),
            const SizedBox(height: 10),
            SecondaryButton(
              key: SalarySetupScreen.skipKey,
              label: strings.skipForNow,
              onPressed: _saving ? null : _skip,
            ),
          ],
        ),
      ),
    );
  }
}
