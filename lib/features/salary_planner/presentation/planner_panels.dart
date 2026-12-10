import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/price_display.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/core/widgets/secondary_button.dart';
import 'package:day_one_budget/core/widgets/status_badges.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/salary_planner/domain/cycle_budget.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_models.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_planner_controller.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class CycleTimeline extends StatelessWidget {
  const CycleTimeline({
    required this.cycles,
    required this.selectedId,
    required this.onSelected,
    super.key,
  });

  final List<SalaryCycle> cycles;
  final String selectedId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final cycle in cycles) ...[
            ChoiceChip(
              key: Key('cycle-chip-${cycle.id}'),
              label: Text(formatDayMonthYear(cycle.start)),
              selected: cycle.id == selectedId,
              onSelected: (_) => onSelected(cycle.id),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class EarnerIncomeSection extends StatelessWidget {
  const EarnerIncomeSection({
    required this.budget,
    required this.strings,
    super.key,
  });

  final CycleBudget budget;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: const Key('household-income'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _IncomeLine(
            label: strings.expectedSalary,
            value: formatPkr(budget.expectedSalary),
            lineKey: const Key('household-expected'),
          ),
          _IncomeLine(
            label: strings.totalReceived,
            value: formatPkr(budget.salaryReceived),
            lineKey: const Key('household-received'),
          ),
          _IncomeLine(
            label: strings.salaryPending,
            value: formatPkr(budget.salaryPending),
            lineKey: const Key('household-pending'),
          ),
          for (final earner in budget.earners) ...[
            const SizedBox(height: 8),
            Text(
              earner.active ? earner.name : '${earner.name} · ${strings.inactiveEarner}',
              key: Key('earner-income-${earner.memberId}'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            Text(
              strings.earnerSalaryLine(
                formatPkr(earner.expectedAmount),
                formatPkr(earner.receivedAmount),
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _IncomeLine extends StatelessWidget {
  const _IncomeLine({
    required this.label,
    required this.value,
    required this.lineKey,
  });

  final String label;
  final String value;
  final Key lineKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          Text(value, key: lineKey),
        ],
      ),
    );
  }
}

class BudgetSummaryCards extends StatelessWidget {
  const BudgetSummaryCards({
    required this.budget,
    required this.strings,
    this.onEditSavings,
    super.key,
  });

  final CycleBudget budget;
  final AppStrings strings;
  final VoidCallback? onEditSavings;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _SummaryCard(
        cardKey: const Key('salary-received'),
        label: strings.confirmedIncome,
        amount: budget.salaryReceived,
        emphasize: true,
      ),
      _SummaryCard(
        cardKey: const Key('salary-pending'),
        label: strings.salaryPending,
        amount: budget.salaryPending,
      ),
      _SummaryCard(
        cardKey: const Key('fixed-expenses'),
        label: strings.fixedExpenses,
        amount: budget.fixedExpenses,
      ),
      _SummaryCard(
        cardKey: const Key('approved-requests'),
        label: strings.allocatedAmount,
        amount: budget.approvedAllocated,
        caption: strings.allocatedReserved,
      ),
      _SummaryCard(
        cardKey: const Key('installments'),
        label: strings.installments,
        amount: budget.installments,
      ),
      _SummaryCard(
        cardKey: const Key('actual-spent'),
        label: strings.actualSpent,
        amount: budget.actualSpent,
        caption: strings.actualSpentCaption,
      ),
      _SummaryCard(
        cardKey: const Key('savings-allocation'),
        label: strings.savingsAllocation,
        amount: budget.savings,
        footer: onEditSavings == null
            ? null
            : TextButton(
                key: const Key('edit-savings'),
                onPressed: onEditSavings,
                child: Text(strings.savingsAllocation),
              ),
      ),
      _SummaryCard(
        cardKey: const Key('flexible-balance'),
        label: strings.flexibleBalance,
        amount: budget.flexible,
        emphasize: true,
        caption: budget.salaryReceived <= 0 && budget.expectedSalary > 0
            ? strings.expectedNotSpendable
            : null,
      ),
      _SummaryCard(
        cardKey: const Key('waiting-requests'),
        label: strings.waitingRequests,
        caption: strings.waitingCount(budget.waitingLines.length),
      ),
    ];
    return Column(
      children: [
        for (var index = 0; index < cards.length; index += 2) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: cards[index]),
              const SizedBox(width: 10),
              Expanded(
                child: index + 1 < cards.length
                    ? cards[index + 1]
                    : const SizedBox.shrink(),
              ),
            ],
          ),
          if (index + 2 < cards.length) const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.cardKey,
    required this.label,
    this.amount,
    this.caption,
    this.emphasize = false,
    this.footer,
  });

  final Key cardKey;
  final String label;
  final double? amount;
  final String? caption;
  final bool emphasize;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: cardKey,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          if (amount != null)
            PriceDisplay(
              amount: amount!,
              emphasis: emphasize ? PriceEmphasis.large : PriceEmphasis.regular,
            ),
          if (caption != null)
            Text(caption!, style: Theme.of(context).textTheme.titleMedium),
          if (footer != null) footer!,
        ],
      ),
    );
  }
}

class AllocationChart extends StatelessWidget {
  const AllocationChart({required this.budget, required this.strings, super.key});

  final CycleBudget budget;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final entries = <(String, double, Color)>[
      (strings.fixedExpenses, budget.fixedExpenses, AppColors.navy),
      (strings.approvedRequests, budget.approvedAllocated, AppColors.emerald),
      (strings.installments, budget.installments, AppColors.info),
      (strings.savingsAllocation, budget.savings, AppColors.warning),
      (
        strings.flexibleBalance,
        budget.flexible < 0 ? 0 : budget.flexible,
        AppColors.emeraldDark,
      ),
    ];
    var maxY = 1.0;
    for (final entry in entries) {
      if (entry.$2 > maxY) maxY = entry.$2;
    }
    return AppCard(
      key: const Key('allocation-chart'),
      child: SizedBox(
        height: 200,
        child: BarChart(
          BarChartData(
            maxY: maxY * 1.15,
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
                  reservedSize: 32,
                  getTitlesWidget: (value, meta) {
                    final index = value.toInt();
                    if (index < 0 || index >= entries.length) {
                      return const SizedBox.shrink();
                    }
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        entries[index].$1.split(' ').first,
                        style: const TextStyle(
                            fontSize: 10, color: AppColors.muted),
                      ),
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
                      toY: entries[index].$2,
                      color: entries[index].$3,
                      width: 14,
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

class RequestAllocationCard extends ConsumerStatefulWidget {
  const RequestAllocationCard({
    required this.line,
    required this.strings,
    required this.canAllocate,
    required this.canDefer,
    required this.deferCycles,
    super.key,
  });

  final RequestBudgetLine line;
  final AppStrings strings;
  final bool canAllocate;
  final bool canDefer;
  final List<SalaryCycle> deferCycles;

  @override
  ConsumerState<RequestAllocationCard> createState() =>
      _RequestAllocationCardState();
}

class _RequestAllocationCardState extends ConsumerState<RequestAllocationCard> {
  String? _error;
  var _saving = false;

  Future<void> _allocate() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref
          .read(salaryPlannerControllerProvider.notifier)
          .allocateRequest(widget.line.request.id);
    } on AppException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _defer() async {
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => DeferRequestSheet(
        requestId: widget.line.request.id,
        cycles: widget.deferCycles,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final line = widget.line;
    final strings = widget.strings;
    final request = line.request;
    final border = line.overdue
        ? AppColors.warning
        : line.carriedForward
            ? AppColors.info
            : null;
    final showAllocate =
        widget.canAllocate && request.status == RequestStatus.approved;
    final showDefer =
        widget.canDefer && request.status == RequestStatus.approved;
    return AppCard(
      borderColor: border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(request.productName,
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              PriorityBadge(
                kind: _priorityKind(request.priority),
                label: strings.priorityLabel(request.priority),
              ),
              RequestStatusBadge(
                kind: _statusKind(request.status),
                label: strings.statusLabel(request.status),
              ),
              if (line.overdue) _Flag(label: strings.overdue, color: AppColors.warning),
              if (line.carriedForward)
                _Flag(label: strings.carriedForward, color: AppColors.info),
              if (line.allocated)
                _Flag(label: strings.allocatedLabel, color: AppColors.emeraldDark),
            ],
          ),
          const SizedBox(height: 8),
          PriceDisplay(amount: line.amount),
          if (showAllocate || showDefer) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (showAllocate)
                  Expanded(
                    child: line.allocated
                        ? Text(strings.allocatedLabel,
                            style: Theme.of(context).textTheme.bodySmall)
                        : SecondaryButton(
                            key: Key('allocate-${request.id}'),
                            label: strings.allocate,
                            onPressed: _saving ? null : _allocate,
                          ),
                  ),
                if (showAllocate && showDefer) const SizedBox(width: 8),
                if (showDefer)
                  Expanded(
                    child: SecondaryButton(
                      key: Key('defer-${request.id}'),
                      label: strings.deferRequest,
                      onPressed: _saving ? null : _defer,
                    ),
                  ),
              ],
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppColors.danger)),
          ],
        ],
      ),
    );
  }

  PriorityKind _priorityKind(RequestPriority priority) => switch (priority) {
        RequestPriority.low => PriorityKind.low,
        RequestPriority.normal => PriorityKind.normal,
        RequestPriority.high => PriorityKind.high,
        RequestPriority.urgent => PriorityKind.urgent,
      };

  RequestStatusKind _statusKind(RequestStatus status) => switch (status) {
        RequestStatus.pending => RequestStatusKind.pending,
        RequestStatus.approved => RequestStatusKind.approved,
        RequestStatus.deferred => RequestStatusKind.deferred,
        RequestStatus.rejected => RequestStatusKind.rejected,
      };
}

class _Flag extends StatelessWidget {
  const _Flag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label,
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: color, fontWeight: FontWeight.w600)),
    );
  }
}

class AllocationIdeas extends StatelessWidget {
  const AllocationIdeas({required this.budget, required this.strings, super.key});

  final CycleBudget budget;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(strings.allocationIdeas),
        Text(strings.ideaPlaceholder,
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 10),
        for (final idea in budget.ideas) ...[
          AppCard(
            key: Key('idea-${idea.kind.name}'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_title(idea), style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 6),
                Text(_body(idea), style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  String _title(AllocationIdea idea) => switch (idea.kind) {
        AllocationIdeaKind.urgentFirst => strings.urgentFirst,
        AllocationIdeaKind.protectSavings => strings.protectSavings,
        AllocationIdeaKind.holdForNext => strings.holdForNext,
      };

  String _body(AllocationIdea idea) => switch (idea.kind) {
        AllocationIdeaKind.urgentFirst => strings.ideaUrgentBody(
            formatPkr(idea.suggestedRequestTotal), idea.requestCount),
        AllocationIdeaKind.protectSavings =>
          strings.ideaSavingsBody(formatPkr(idea.suggestedSavings)),
        AllocationIdeaKind.holdForNext => strings.ideaHoldBody(idea.requestCount),
      };
}

class DeferRequestSheet extends ConsumerStatefulWidget {
  const DeferRequestSheet({
    required this.requestId,
    required this.cycles,
    super.key,
  });

  final String requestId;
  final List<SalaryCycle> cycles;

  static const reasonKey = Key('planner-defer-reason');
  static const confirmKey = Key('planner-defer-confirm');

  @override
  ConsumerState<DeferRequestSheet> createState() => _DeferRequestSheetState();
}

class _DeferRequestSheetState extends ConsumerState<DeferRequestSheet> {
  final _reason = TextEditingController();
  String? _cycleId;
  String? _error;
  var _saving = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    final strings = ref.read(stringsProvider);
    if (_reason.text.trim().isEmpty) {
      setState(() => _error = strings.deferReasonRequired);
      return;
    }
    if (_cycleId == null) {
      setState(() => _error = strings.cycleRequired);
      return;
    }
    final cycle = widget.cycles.firstWhere((item) => item.id == _cycleId);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(salaryPlannerControllerProvider.notifier).deferApproved(
            requestId: widget.requestId,
            reason: _reason.text,
            targetCycleStart: cycle.start,
          );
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
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 20, 20, bottom + 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(strings.deferRequest,
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            AppTextField(
              key: DeferRequestSheet.reasonKey,
              controller: _reason,
              label: strings.deferReason,
            ),
            const SizedBox(height: 8),
            RadioGroup<String>(
              groupValue: _cycleId,
              onChanged: (value) => setState(() => _cycleId = value),
              child: Column(
                children: [
                  for (final cycle in widget.cycles)
                    RadioListTile<String>(
                      key: Key('target-cycle-${cycle.id}'),
                      value: cycle.id,
                      title: Text(
                        strings.cycleRange(
                          formatDayMonthYear(cycle.start),
                          formatDayMonthYear(cycle.end),
                        ),
                      ),
                      contentPadding: EdgeInsets.zero,
                    ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AppColors.danger)),
            ],
            const SizedBox(height: 12),
            PrimaryButton(
              key: DeferRequestSheet.confirmKey,
              label: strings.confirmDefer,
              loading: _saving,
              onPressed: _confirm,
            ),
          ],
        ),
      ),
    );
  }
}

class SavingsSheet extends ConsumerStatefulWidget {
  const SavingsSheet({required this.current, super.key});

  final double current;

  @override
  ConsumerState<SavingsSheet> createState() => _SavingsSheetState();
}

class _SavingsSheetState extends ConsumerState<SavingsSheet> {
  late final TextEditingController _amount = TextEditingController(
    text: widget.current.round().toString(),
  );
  String? _error;
  var _saving = false;

  @override
  void dispose() {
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
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(salaryPlannerControllerProvider.notifier).setSavings(amount);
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
          Text(strings.savingsAllocation,
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          AppTextField(
            key: const Key('savings-amount'),
            controller: _amount,
            label: strings.amount,
            keyboardType: TextInputType.number,
            prefixText: 'Rs ',
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppColors.danger)),
          ],
          const SizedBox(height: 12),
          PrimaryButton(
            key: const Key('save-savings'),
            label: strings.save,
            loading: _saving,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
