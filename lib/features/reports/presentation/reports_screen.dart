import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/reports/domain/household_report.dart';
import 'package:day_one_budget/features/salary_planner/domain/cycle_budget.dart';
import 'package:day_one_budget/features/salary_planner/presentation/independent_salary_widgets.dart';
import 'package:day_one_budget/features/session/presentation/session_controller.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class ReportFilter extends Notifier<({ReportRange range, DateTime? from, DateTime? to})> {
  @override
  ({ReportRange range, DateTime? from, DateTime? to}) build() =>
      (range: ReportRange.current, from: null, to: null);

  void select(ReportRange range) =>
      state = (range: range, from: state.from, to: state.to);

  void dates(DateTime? from, DateTime? to) =>
      state = (range: ReportRange.custom, from: from, to: to);
}

final reportFilterProvider =
    NotifierProvider<ReportFilter, ({ReportRange range, DateTime? from, DateTime? to})>(
  ReportFilter.new,
);

class ReportsController extends AsyncNotifier<HouseholdReport> {
  @override
  Future<HouseholdReport> build() {
    ref.watch(householdEpochProvider);
    final session = ref.watch(sessionControllerProvider);
    final filter = ref.watch(reportFilterProvider);
    if (session == null) return Future.error(StateError('signed out'));
    if (filter.range == ReportRange.custom &&
        (filter.from == null || filter.to == null)) {
      return ref.read(reportsRepositoryProvider).load(
            actor: session,
            range: ReportRange.current,
          );
    }
    return ref.read(reportsRepositoryProvider).load(
          actor: session,
          range: filter.range,
          from: filter.from,
          to: filter.to,
        );
  }
}

final reportsControllerProvider =
    AsyncNotifierProvider<ReportsController, HouseholdReport>(
  ReportsController.new,
);

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final report = ref.watch(reportsControllerProvider);
    final filter = ref.watch(reportFilterProvider);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(title: Text(strings.reports)),
      body: report.when(
        loading: () => LoadingView(message: strings.loading),
        error: (error, _) => ErrorState(
          title: strings.errorTitle,
          message: error.toString(),
          retryLabel: strings.retry,
          onRetry: () => ref.invalidate(reportsControllerProvider),
        ),
        data: (data) => ListView(
          key: const Key('reports-scroll'),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final range in ReportRange.values) ...[
                    ChoiceChip(
                      key: Key('report-range-${range.name}'),
                      label: Text(_rangeLabel(strings, range)),
                      selected: filter.range == range,
                      onSelected: (_) async {
                        if (range == ReportRange.custom) {
                          await _pickCustom(context, ref);
                          return;
                        }
                        ref.read(reportFilterProvider.notifier).select(range);
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (data.cycles.isNotEmpty)
              HouseholdCashFlowLoader(
                from: data.cycles.first.cycle.start,
                to: data.cycles.last.cycle.end
                    .subtract(const Duration(days: 1)),
              ),
            const SizedBox(height: 16),
            _SummaryGrid(report: data),
            const SizedBox(height: 16),
            _ChartCard(
              title: strings.categorySpendingChart,
              chartKey: const Key('report-category-chart'),
              empty: data.categoryTotals.isEmpty,
              emptyLabel: strings.noReportData,
              child: _CategoryDonut(totals: data.categoryTotals),
            ),
            const SizedBox(height: 12),
            _ChartCard(
              title: strings.spendingTrend,
              chartKey: const Key('report-trend-chart'),
              empty: data.cycles.isEmpty,
              emptyLabel: strings.noReportData,
              child: _CycleBars(
                cycles: data.cycles,
                value: (cycle) => cycle.actualSpent,
                color: AppColors.emerald,
              ),
            ),
            const SizedBox(height: 12),
            _ChartCard(
              title: strings.incomeComparison,
              chartKey: const Key('report-income-chart'),
              empty: data.cycles.isEmpty,
              emptyLabel: strings.noReportData,
              child: _PairedBars(
                cycles: data.cycles,
                first: (cycle) => cycle.expectedSalary,
                second: (cycle) => cycle.salaryReceived,
                firstColor: AppColors.navy,
                secondColor: AppColors.emerald,
              ),
            ),
            const SizedBox(height: 12),
            _ChartCard(
              title: strings.allocationVsActual,
              chartKey: const Key('report-allocation-chart'),
              empty: data.cycles.isEmpty,
              emptyLabel: strings.noReportData,
              child: _PairedBars(
                cycles: data.cycles,
                first: (cycle) => cycle.approvedAllocated,
                second: (cycle) => cycle.actualSpent,
                firstColor: AppColors.warning,
                secondColor: AppColors.info,
              ),
            ),
            const SizedBox(height: 12),
            _ChartCard(
              title: strings.earnerContribution,
              chartKey: const Key('report-earner-chart'),
              empty: data.earners.isEmpty,
              emptyLabel: strings.noReportData,
              child: _NamedBars(
                labels: [for (final earner in data.earners) earner.name],
                values: [for (final earner in data.earners) earner.received.toDouble()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickCustom(BuildContext context, WidgetRef ref) async {
    final today = dateOnly(ref.read(mockStoreProvider).today());
    final from = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: DateTime(today.year - 5),
      lastDate: today,
    );
    if (from == null || !context.mounted) return;
    final to = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: dateOnly(from),
      lastDate: today,
    );
    if (to == null) return;
    ref.read(reportFilterProvider.notifier).dates(dateOnly(from), dateOnly(to));
  }
}

String _rangeLabel(AppStrings strings, ReportRange range) {
  return switch (range) {
    ReportRange.current => strings.currentCycle,
    ReportRange.previous => strings.previousCycle,
    ReportRange.last3 => strings.last3Cycles,
    ReportRange.last6 => strings.last6Cycles,
    ReportRange.last12 => strings.last12Cycles,
    ReportRange.allHistory => strings.allHistory,
    ReportRange.custom => strings.customRange,
  };
}

class _SummaryGrid extends ConsumerWidget {
  const _SummaryGrid({required this.report});

  final HouseholdReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final cards = [
      (strings.expectedSalary, report.expectedIncome, 'report-expected'),
      (strings.salaryReceived, report.receivedIncome, 'report-received'),
      (strings.fixedExpenses, report.fixedCommitments, 'report-fixed'),
      (strings.actualSpent, report.actualSpending, 'report-actual'),
      (strings.savingsAllocation, report.savings, 'report-savings'),
      (strings.flexibleBalance, report.flexible, 'report-flexible'),
    ];
    return Column(
      children: [
        for (var index = 0; index < cards.length; index += 2) ...[
          Row(
            children: [
              Expanded(child: _Metric(cards[index])),
              const SizedBox(width: 10),
              Expanded(child: _Metric(cards[index + 1])),
            ],
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.entry);

  final (String, double, String) entry;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: Key(entry.$3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(entry.$1, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          Text(
            formatPkr(entry.$2),
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.w700,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.chartKey,
    required this.empty,
    required this.emptyLabel,
    required this.child,
  });

  final String title;
  final Key chartKey;
  final bool empty;
  final String emptyLabel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      key: chartKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          SizedBox(
            height: 180,
            child: empty
                ? Center(child: Text(emptyLabel))
                : child,
          ),
        ],
      ),
    );
  }
}

const _sliceColors = [
  AppColors.emerald,
  AppColors.navy,
  AppColors.info,
  AppColors.warning,
  AppColors.emeraldDark,
  AppColors.navySoft,
];

class _CategoryDonut extends ConsumerWidget {
  const _CategoryDonut({required this.totals});

  final Map<ExpenseCategory, int> totals;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(stringsProvider);
    final entries = totals.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return PieChart(
      PieChartData(
        sectionsSpace: 2,
        centerSpaceRadius: 36,
        sections: [
          for (var index = 0; index < entries.length; index++)
            PieChartSectionData(
              value: entries[index].value.toDouble(),
              color: _sliceColors[index % _sliceColors.length],
              radius: 28,
              title: strings.categoryLabel(entries[index].key).split(' ').first,
              titleStyle: const TextStyle(
                color: Colors.white,
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }
}

class _CycleBars extends StatelessWidget {
  const _CycleBars({
    required this.cycles,
    required this.value,
    required this.color,
  });

  final List<CycleBudget> cycles;
  final double Function(CycleBudget cycle) value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    var maxY = 1.0;
    for (final cycle in cycles) {
      final amount = value(cycle);
      if (amount > maxY) maxY = amount;
    }
    return BarChart(
      BarChartData(
        maxY: maxY * 1.2,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(enabled: false),
        titlesData: _bottomTitles([
          for (final cycle in cycles) formatDayMonth(cycle.cycle.start),
        ]),
        barGroups: [
          for (var index = 0; index < cycles.length; index++)
            BarChartGroupData(
              x: index,
              barRods: [
                BarChartRodData(
                  toY: value(cycles[index]),
                  color: color,
                  width: 12,
                  borderRadius: BorderRadius.circular(6),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _PairedBars extends StatelessWidget {
  const _PairedBars({
    required this.cycles,
    required this.first,
    required this.second,
    required this.firstColor,
    required this.secondColor,
  });

  final List<CycleBudget> cycles;
  final double Function(CycleBudget cycle) first;
  final double Function(CycleBudget cycle) second;
  final Color firstColor;
  final Color secondColor;

  @override
  Widget build(BuildContext context) {
    var maxY = 1.0;
    for (final cycle in cycles) {
      final high = first(cycle) > second(cycle) ? first(cycle) : second(cycle);
      if (high > maxY) maxY = high;
    }
    return BarChart(
      BarChartData(
        maxY: maxY * 1.2,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(enabled: false),
        titlesData: _bottomTitles([
          for (final cycle in cycles) formatDayMonth(cycle.cycle.start),
        ]),
        barGroups: [
          for (var index = 0; index < cycles.length; index++)
            BarChartGroupData(
              x: index,
              barRods: [
                BarChartRodData(
                  toY: first(cycles[index]),
                  color: firstColor,
                  width: 8,
                  borderRadius: BorderRadius.circular(4),
                ),
                BarChartRodData(
                  toY: second(cycles[index]),
                  color: secondColor,
                  width: 8,
                  borderRadius: BorderRadius.circular(4),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _NamedBars extends StatelessWidget {
  const _NamedBars({required this.labels, required this.values});

  final List<String> labels;
  final List<double> values;

  @override
  Widget build(BuildContext context) {
    var maxY = 1.0;
    for (final value in values) {
      if (value > maxY) maxY = value;
    }
    return BarChart(
      BarChartData(
        maxY: maxY * 1.2,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        barTouchData: BarTouchData(enabled: false),
        titlesData: _bottomTitles([
          for (final label in labels) label.split(' ').first,
        ]),
        barGroups: [
          for (var index = 0; index < values.length; index++)
            BarChartGroupData(
              x: index,
              barRods: [
                BarChartRodData(
                  toY: values[index],
                  color: AppColors.navy,
                  width: 14,
                  borderRadius: BorderRadius.circular(6),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

FlTitlesData _bottomTitles(List<String> labels) {
  return FlTitlesData(
    topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 28,
        getTitlesWidget: (value, meta) {
          final index = value.toInt();
          if (index < 0 || index >= labels.length) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              labels[index],
              style: const TextStyle(fontSize: 10, color: AppColors.muted),
            ),
          );
        },
      ),
    ),
  );
}
