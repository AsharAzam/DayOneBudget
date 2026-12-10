import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/price_display.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/core/widgets/secondary_button.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/purchase_scheduler/presentation/purchase_scheduler_controller.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class PurchaseSchedulerScreen extends ConsumerWidget {
  const PurchaseSchedulerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final plans = ref.watch(purchaseSchedulerControllerProvider);
    return Scaffold(
      appBar: AppBar(title: Text(strings.schedule)),
      body: plans.when(
        loading: () => LoadingView(message: strings.loading),
        error: (error, _) => ErrorState(
          title: strings.errorTitle,
          message: error.toString(),
          retryLabel: strings.retry,
          onRetry: () => ref.invalidate(purchaseSchedulerControllerProvider),
        ),
        data: (items) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              InfoBanner(message: strings.scheduleNotice),
              const SizedBox(height: 16),
              if (items.isEmpty)
                EmptyState(
                    title: strings.emptySchedule,
                    message: strings.emptyScheduleBody)
              else
                for (final item in items) ...[
                  AppCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(item.name,
                                  style:
                                      Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 4),
                              Text(formatDayMonthYear(item.plannedDate),
                                  style: Theme.of(context).textTheme.bodySmall),
                              if (item.note.isNotEmpty)
                                Text(item.note,
                                    style:
                                        Theme.of(context).textTheme.bodySmall),
                            ],
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            PriceDisplay(amount: item.estimatedAmount),
                            TextButton(
                              onPressed: () async {
                                final confirmed = await ConfirmationDialog.show(
                                  context,
                                  title: strings.removePlan,
                                  message: strings.scheduleNotice,
                                  confirmLabel: strings.removePlan,
                                  cancelLabel: strings.cancel,
                                  destructive: true,
                                );
                                if (!confirmed) return;
                                await ref
                                    .read(purchaseSchedulerControllerProvider
                                        .notifier)
                                    .remove(item.id);
                              },
                              child: Text(strings.removePlan),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
              const SizedBox(height: 8),
              PrimaryButton(
                label: strings.addPlan,
                icon: Icons.add_rounded,
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  useRootNavigator: true,
                  isScrollControlled: true,
                  backgroundColor: Colors.white,
                  shape: const RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  builder: (context) => const _AddPlanSheet(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AddPlanSheet extends ConsumerStatefulWidget {
  const _AddPlanSheet();

  @override
  ConsumerState<_AddPlanSheet> createState() => _AddPlanSheetState();
}

class _AddPlanSheetState extends ConsumerState<_AddPlanSheet> {
  final _name = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime? _date;
  SalaryCycle? _cycle;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_loadCycle);
  }

  Future<void> _loadCycle() async {
    final cycle = await ref
        .read(purchaseSchedulerControllerProvider.notifier)
        .currentCycle();
    if (mounted) setState(() => _cycle = cycle);
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final strings = ref.read(stringsProvider);
    final amount = parseAmount(_amount.text);
    final date = _date;
    if (_name.text.trim().isEmpty || amount == null || date == null) {
      setState(() => _error = strings.requiredField);
      return;
    }
    try {
      await ref.read(purchaseSchedulerControllerProvider.notifier).add(
            name: _name.text,
            estimatedAmount: amount,
            plannedDate: date,
            note: _note.text,
          );
      if (mounted) Navigator.of(context).pop();
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final cycle = _cycle;
    return Padding(
      padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 20,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(strings.addPlan, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(strings.outsideCycle,
              style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          AppTextField(controller: _name, label: strings.productName),
          const SizedBox(height: 12),
          AppTextField(
            controller: _amount,
            label: strings.estimatedPrice,
            keyboardType: TextInputType.number,
            prefixText: 'Rs ',
          ),
          const SizedBox(height: 12),
          AppTextField(controller: _note, label: strings.noteLabel),
          const SizedBox(height: 12),
          SecondaryButton(
            label: _date == null
                ? strings.plannedDate
                : formatDayMonthYear(_date!),
            icon: Icons.event_rounded,
            onPressed: cycle == null
                ? null
                : () async {
                    final last = cycle.end.subtract(const Duration(days: 1));
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: cycle.contains(DateTime.now())
                          ? DateTime.now()
                          : cycle.start,
                      firstDate: cycle.start,
                      lastDate: last.isBefore(cycle.start) ? cycle.start : last,
                    );
                    if (picked != null) setState(() => _date = picked);
                  },
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppColors.danger)),
          ],
          const SizedBox(height: 12),
          PrimaryButton(label: strings.save, onPressed: _save),
        ],
      ),
    );
  }
}
