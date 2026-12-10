import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/price_display.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/core/widgets/secondary_button.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/family_permissions/domain/permission_policy.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/features/salary_planner/presentation/earner_planner_panel.dart';
import 'package:day_one_budget/features/salary_planner/presentation/planner_panels.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_confirmation_sheet.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_planner_controller.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_settings_screen.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SalaryPlannerScreen extends ConsumerWidget {
  const SalaryPlannerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final session = ref.watch(sessionControllerProvider);
    final plan = ref.watch(salaryPlannerControllerProvider);
    final canEdit = session?.permissions.canEditSalaryPlan ?? false;
    final canDefer = session != null && PermissionPolicy.canDecide(session);
    final canConfirm =
        session != null && PermissionPolicy.canConfirmSalary(session);
    final salaryConfigured = ref.watch(salaryConfiguredProvider);
    return Scaffold(
      appBar: AppBar(title: Text(strings.plan)),
      body: plan.when(
        loading: () => LoadingView(message: strings.loading),
        error: (error, _) => ErrorState(
          title: strings.errorTitle,
          message: error.toString(),
          retryLabel: strings.retry,
          onRetry: () => ref.invalidate(salaryPlannerControllerProvider),
        ),
        data: (data) {
          if (data == null) {
            return EmptyState(
                title: strings.plan, message: strings.memberHomeNote);
          }
          if (!salaryConfigured) {
            return EmptyState(
              title: strings.salarySetupTitle,
              message: strings.salaryNotConfigured,
              actionLabel: canConfirm ? strings.setUpSalary : null,
              onAction: canConfirm
                  ? () => context.push(RoutePaths.salarySettings)
                  : null,
            );
          }
          final openCycle = data.isCurrent && !data.isPreview;
          final deferCycles = data.timeline
              .where((cycle) => cycle.start.isAfter(data.cycle.start))
              .toList();
          return ListView(
            key: const Key('planner-scroll'),
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              CycleTimeline(
                cycles: data.timeline,
                selectedId: data.cycle.id,
                onSelected: (id) => ref
                    .read(salaryPlannerControllerProvider.notifier)
                    .selectCycle(id),
              ),
              const SizedBox(height: 12),
              Text(
                strings.cycleRange(
                  formatDayMonthYear(data.cycle.start),
                  formatDayMonthYear(data.cycle.end),
                ),
                key: const Key('cycle-range'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              HouseholdCycleBalance(budget: data),
              const SizedBox(height: 8),
              Text(strings.daysLeft(data.daysRemaining)),
              const SizedBox(height: 12),
              InfoBanner(message: strings.noAutomaticPayments),
              if (openCycle &&
                  canConfirm &&
                  (data.salaryReceived <= 0 || data.salaryPending > 0)) ...[
                const SizedBox(height: 12),
                PrimaryButton(
                  key: const Key('planner-confirm-salary'),
                  label: data.salaryReceived <= 0
                      ? strings.confirmSalaryReceived
                      : strings.addAnotherPayment,
                  onPressed: () => showSalaryConfirmationSheet(context),
                ),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const Key('planner-salary-history'),
                  onPressed: () => context.push(RoutePaths.salaryHistory),
                  child: Text(strings.viewPaymentHistory),
                ),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  children: [
                    TextButton(
                      key: const Key('planner-expense-history'),
                      onPressed: () => context.push(RoutePaths.expenseHistory),
                      child: Text(strings.expenseHistory),
                    ),
                    if (session?.permissions.canManageExpenses ?? false)
                      TextButton(
                        key: const Key('planner-add-expense'),
                        onPressed: () => context.push(RoutePaths.expenseNew),
                        child: Text(strings.addActualExpense),
                      ),
                  ],
                ),
              ),
              if (data.isPreview) ...[
                const SizedBox(height: 10),
                Text(strings.cyclePreview,
                    style: Theme.of(context).textTheme.bodySmall),
              ],
              if (!openCycle && !data.isPreview) ...[
                const SizedBox(height: 10),
                Text(strings.pastCycleLocked,
                    style: Theme.of(context).textTheme.bodySmall),
              ],
              if (data.isOverBudget) ...[
                const SizedBox(height: 12),
                Text(strings.overBudget,
                    style: const TextStyle(color: AppColors.danger)),
              ],
              const SizedBox(height: 16),
              ExpansionTile(
                key: const Key('earner-cycle-section'),
                title: const Text('Earner cycles'),
                children: const [
                  EarnerPlannerPanel(),
                ],
              ),
              const SizedBox(height: 16),
              EarnerIncomeSection(budget: data, strings: strings),
              const SizedBox(height: 16),
              BudgetSummaryCards(
                budget: data,
                strings: strings,
                onEditSavings: openCycle && canEdit
                    ? () => showModalBottomSheet<void>(
                          context: context,
                          useRootNavigator: true,
                          isScrollControlled: true,
                          backgroundColor: Colors.white,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.vertical(
                                top: Radius.circular(24)),
                          ),
                          builder: (context) =>
                              SavingsSheet(current: data.savings),
                        )
                    : null,
              ),
              const SizedBox(height: 16),
              AllocationChart(budget: data, strings: strings),
              SectionLabel(strings.readyToAllocate),
              Text(strings.onlyApproved,
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 10),
              for (final line in data.approvedLines) ...[
                RequestAllocationCard(
                  line: line,
                  strings: strings,
                  canAllocate: openCycle && canEdit,
                  canDefer: openCycle && canDefer,
                  deferCycles: deferCycles,
                ),
                const SizedBox(height: 10),
              ],
              SectionLabel(strings.waitingRequests),
              for (final line in data.waitingLines) ...[
                RequestAllocationCard(
                  line: line,
                  strings: strings,
                  canAllocate: false,
                  canDefer: false,
                  deferCycles: deferCycles,
                ),
                const SizedBox(height: 10),
              ],
              if (openCycle) AllocationIdeas(budget: data, strings: strings),
              SectionLabel(strings.fixedExpenses),
              _CategoryChart(expenses: data.expenses, strings: strings),
              const SizedBox(height: 8),
              for (final expense in data.expenses) ...[
                _ExpenseRow(
                  expense: expense,
                  strings: strings,
                  onTap: openCycle && canEdit
                      ? () => showModalBottomSheet<void>(
                            context: context,
                            useRootNavigator: true,
                            isScrollControlled: true,
                            backgroundColor: Colors.white,
                            shape: const RoundedRectangleBorder(
                              borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(24)),
                            ),
                            builder: (context) =>
                                ExpenseEditorSheet(expense: expense),
                          )
                      : null,
                ),
                const SizedBox(height: 10),
              ],
              if (openCycle && canEdit) ...[
                const SizedBox(height: 8),
                SecondaryButton(
                  label: strings.addExpense,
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
                    builder: (context) => const ExpenseEditorSheet(),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({required this.expense, required this.strings, this.onTap});

  final CycleExpense expense;
  final AppStrings strings;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(expense.name,
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(
                      expense.isRecurringInstance
                          ? strings.recurring
                          : strings.thisCycleOnly,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              PriceDisplay(amount: expense.amount),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryChart extends StatelessWidget {
  const _CategoryChart({required this.expenses, required this.strings});

  final List<CycleExpense> expenses;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final totals = <ExpenseCategory, double>{};
    for (final expense in expenses) {
      totals[expense.category] =
          (totals[expense.category] ?? 0) + expense.amount;
    }
    final entries = totals.entries.toList();
    if (entries.isEmpty) return const SizedBox.shrink();
    var maxY = 1.0;
    for (final entry in entries) {
      if (entry.value > maxY) maxY = entry.value;
    }
    return AppCard(
      child: SizedBox(
        height: 190,
        child: BarChart(
          BarChartData(
            maxY: maxY * 1.2,
            alignment: BarChartAlignment.spaceAround,
            gridData: const FlGridData(show: false),
            borderData: FlBorderData(show: false),
            barTouchData: BarTouchData(enabled: false),
            titlesData: FlTitlesData(
              topTitles:
                  const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles:
                  const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              leftTitles:
                  const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 28,
                  getTitlesWidget: (value, meta) {
                    final index = value.toInt();
                    if (index < 0 || index >= entries.length) {
                      return const SizedBox.shrink();
                    }
                    return Text(
                      strings.categoryShort(entries[index].key),
                      style:
                          const TextStyle(fontSize: 10, color: AppColors.muted),
                    );
                  },
                ),
              ),
            ),
            barGroups: [
              for (var index = 0; index < entries.length; index++)
                BarChartGroupData(
                  x: index,
                  barRods: [
                    BarChartRodData(
                      toY: entries[index].value,
                      color: AppColors.emerald,
                      width: 16,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class ExpenseEditorSheet extends ConsumerStatefulWidget {
  const ExpenseEditorSheet({this.expense, super.key});

  final CycleExpense? expense;

  @override
  ConsumerState<ExpenseEditorSheet> createState() => _ExpenseEditorSheetState();
}

class _ExpenseEditorSheetState extends ConsumerState<ExpenseEditorSheet> {
  late final TextEditingController _name = TextEditingController();
  late final TextEditingController _amount = TextEditingController(
    text:
        widget.expense == null ? '' : widget.expense!.amount.round().toString(),
  );
  ExpenseCategory _category = ExpenseCategory.household;
  bool _updateFuture = false;
  String? _error;
  bool _saving = false;

  bool get _creating => widget.expense == null;

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final strings = ref.read(stringsProvider);
    final amount = parseAmount(_amount.text);
    if (amount == null) {
      setState(() => _error = strings.requiredField);
      return;
    }
    if (_creating && _name.text.trim().isEmpty) {
      setState(() => _error = strings.requiredField);
      return;
    }
    if (_updateFuture) {
      final confirmed = await ConfirmationDialog.show(
        context,
        title: strings.futureConfirmTitle,
        message: strings.futureConfirmBody,
        confirmLabel: strings.updateFutureAmount,
        cancelLabel: strings.cancel,
      );
      if (!confirmed || !mounted) return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final notifier = ref.read(salaryPlannerControllerProvider.notifier);
      if (_creating) {
        await notifier.addOneOff(
            name: _name.text, amount: amount, category: _category);
      } else {
        await notifier.updateExpense(
          expenseId: widget.expense!.id,
          amount: amount,
          updateFutureAmount: _updateFuture,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    final canUpdateFuture = ref
            .watch(sessionControllerProvider)
            ?.permissions
            .canManageRecurringDefaults ??
        false;
    final recurring = widget.expense?.templateId != null;
    return Padding(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_creating ? strings.addExpense : strings.editExpense,
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          if (_creating) ...[
            AppTextField(controller: _name, label: strings.expenseName),
            const SizedBox(height: 12),
          ],
          AppTextField(
            controller: _amount,
            label: strings.amount,
            keyboardType: TextInputType.number,
            prefixText: 'Rs ',
          ),
          if (_creating) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final category in ExpenseCategory.values)
                  ChoiceChip(
                    label: Text(strings.categoryLabel(category)),
                    selected: _category == category,
                    onSelected: (_) => setState(() => _category = category),
                  ),
              ],
            ),
          ],
          if (recurring) ...[
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _updateFuture,
              activeThumbColor: AppColors.emerald,
              title: Text(strings.updateFutureAmount),
              subtitle: Text(canUpdateFuture
                  ? strings.updateFutureHelp
                  : strings.updateFutureLocked),
              onChanged: canUpdateFuture
                  ? (value) => setState(() => _updateFuture = value)
                  : null,
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppColors.danger)),
          ],
          const SizedBox(height: 12),
          PrimaryButton(
              label: strings.save, loading: _saving, onPressed: _save),
        ],
      ),
    );
  }
}
