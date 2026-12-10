import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/price_display.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/core/widgets/secondary_button.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

Future<void> showSalaryConfirmationSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (context) => const SalaryConfirmationSheet(),
  );
}

class SalaryConfirmationSheet extends ConsumerStatefulWidget {
  const SalaryConfirmationSheet({super.key});

  @override
  ConsumerState<SalaryConfirmationSheet> createState() =>
      _SalaryConfirmationSheetState();
}

class _SalaryConfirmationSheetState
    extends ConsumerState<SalaryConfirmationSheet> {
  final _amount = TextEditingController();
  final _notes = TextEditingController();
  SalarySummary? _summary;
  DateTime? _date;
  String? _earnerId;
  SalaryPaymentMethod? _method;
  String? _error;
  bool _saving = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_load);
  }

  @override
  void dispose() {
    _amount.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final summary =
          await ref.read(salaryPlannerRepositoryProvider).salarySummary(null);
      if (!mounted) return;
      final today = dateOnly(summary.today);
      final session = ref.read(sessionControllerProvider);
      final active = [
        for (final earner in summary.earners)
          if (earner.active) earner,
      ];
      String? earnerId;
      if (active.any((item) => item.memberId == session?.member.id)) {
        earnerId = session!.member.id;
      } else if (active.isNotEmpty) {
        earnerId = active.first.memberId;
      }
      setState(() {
        _summary = summary;
        _earnerId = earnerId;
        _date = summary.cycle.contains(today) ? today : summary.cycle.start;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _pickDate(SalarySummary summary) async {
    final first = summary.cycle.start;
    final last = summary.cycle.end.subtract(const Duration(days: 1));
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? first,
      firstDate: first,
      lastDate: last.isBefore(first) ? first : last,
    );
    if (picked == null || !mounted) return;
    setState(() => _date = dateOnly(picked));
  }

  Future<void> _submit() async {
    if (_saving) return;
    final summary = _summary;
    final strings = ref.read(stringsProvider);
    if (summary == null) return;
    final raw = _amount.text.trim();
    if (raw.isEmpty) {
      setState(() => _error = strings.amountRequired);
      return;
    }
    final amount = wholeRupees(raw);
    if (amount == null) {
      setState(() => _error = strings.amountInvalid);
      return;
    }
    if (amount <= 0) {
      setState(() => _error = strings.amountRequired);
      return;
    }
    final date = _date;
    if (date == null || !summary.cycle.contains(date)) {
      setState(() => _error = strings.dateOutsideCycle);
      return;
    }
    final session = ref.read(sessionControllerProvider);
    if (session == null || !PermissionPolicy.canConfirmSalary(session)) {
      setState(() => _error = strings.errorTitle);
      return;
    }
    _saving = true;
    setState(() => _error = null);
    try {
      await ref.read(salaryPlannerRepositoryProvider).confirmSalary(
            actor: session,
            amount: amount,
            receivedDate: date,
            paymentMethod: _method,
            notes: _notes.text,
            earnerMemberId: _earnerId,
          );
      ref.read(householdEpochProvider.notifier).bump();
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pop();
      messenger.showSnackBar(SnackBar(content: Text(strings.salarySaved)));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error is AppException ? error.message : error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final summary = _summary;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final form = summary == null
        ? const SizedBox.shrink()
        : SalaryPaymentForm(
            summary: summary,
            strings: strings,
            amount: _amount,
            notes: _notes,
            date: _date,
            method: _method,
            error: _error,
            saving: _saving,
            earnerId: _earnerId,
            onEarner: (value) => setState(() => _earnerId = value),
            onPickDate: () => _pickDate(summary),
            onMethod: (value) => setState(() => _method = value),
            onSubmit: _submit,
            onCancel: () => Navigator.of(context).pop(),
          );
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.78,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.line,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              strings.confirmSalaryReceived,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Expanded(
                child: Center(child: CircularProgressIndicator()),
              )
            else
              Expanded(child: form),
            if (!_loading && summary == null && _error != null)
              Text(_error!, style: const TextStyle(color: AppColors.danger)),
          ],
        ),
      ),
    );
  }
}

class SalaryPaymentForm extends StatelessWidget {
  const SalaryPaymentForm({
    required this.summary,
    required this.strings,
    required this.amount,
    required this.notes,
    required this.date,
    required this.method,
    required this.saving,
    required this.onPickDate,
    this.earnerId,
    this.onEarner,
    required this.onMethod,
    required this.onSubmit,
    required this.onCancel,
    this.error,
    super.key,
  });

  final SalarySummary summary;
  final AppStrings strings;
  final TextEditingController amount;
  final TextEditingController notes;
  final DateTime? date;
  final SalaryPaymentMethod? method;
  final String? error;
  final bool saving;
  final String? earnerId;
  final ValueChanged<String?>? onEarner;
  final VoidCallback onPickDate;
  final ValueChanged<SalaryPaymentMethod?> onMethod;
  final VoidCallback onSubmit;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(strings.expectedSalary,
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 4),
                PriceDisplay(
                  key: const Key('expected-salary'),
                  amount: summary.expectedAmount,
                ),
                const SizedBox(height: 14),
                if (summary.earners.where((item) => item.active).length > 1)
                  DropdownButtonFormField<String>(
                    key: const Key('salary-earner'),
                    initialValue: earnerId,
                    decoration: InputDecoration(labelText: strings.earnerName),
                    items: [
                      for (final earner in summary.earners)
                        if (earner.active)
                          DropdownMenuItem(
                            value: earner.memberId,
                            child: Text(earner.name),
                          ),
                    ],
                    onChanged: saving ? null : onEarner,
                  ),
                if (summary.earners.where((item) => item.active).length > 1)
                  const SizedBox(height: 14),
                AppTextField(
                  key: const Key('salary-amount'),
                  controller: amount,
                  label: strings.actualAmountReceived,
                  keyboardType: TextInputType.number,
                  prefixText: 'Rs ',
                ),
                const SizedBox(height: 14),
                ListTile(
                  key: const Key('salary-date'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(strings.receivedDate),
                  subtitle: Text(
                    date == null
                        ? strings.receivedDate
                        : formatDayMonthYear(date!),
                  ),
                  trailing: const Icon(Icons.calendar_today_rounded),
                  onTap: saving ? null : onPickDate,
                ),
                const SizedBox(height: 8),
                Text(strings.currencyPkr,
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 14),
                DropdownButtonFormField<SalaryPaymentMethod?>(
                  key: ValueKey(method),
                  initialValue: method,
                  decoration: InputDecoration(labelText: strings.paymentMethod),
                  items: [
                    DropdownMenuItem(
                      value: null,
                      child: Text(strings.notSpecified),
                    ),
                    DropdownMenuItem(
                      value: SalaryPaymentMethod.bankTransfer,
                      child: Text(strings.bankTransfer),
                    ),
                    DropdownMenuItem(
                      value: SalaryPaymentMethod.cash,
                      child: Text(strings.cashPayment),
                    ),
                    DropdownMenuItem(
                      value: SalaryPaymentMethod.other,
                      child: Text(strings.otherMethod),
                    ),
                  ],
                  onChanged: saving ? null : onMethod,
                ),
                const SizedBox(height: 14),
                AppTextField(
                  key: const Key('salary-notes'),
                  controller: notes,
                  label: strings.notes,
                  maxLines: 2,
                ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 8),
          Text(error!, style: const TextStyle(color: AppColors.danger)),
        ],
        const SizedBox(height: 12),
        PrimaryButton(
          key: const Key('salary-confirm-submit'),
          label: strings.confirmSalary,
          loading: saving,
          onPressed: onSubmit,
        ),
        const SizedBox(height: 8),
        SecondaryButton(
          label: strings.cancel,
          onPressed: saving ? null : onCancel,
        ),
      ],
    );
  }
}
