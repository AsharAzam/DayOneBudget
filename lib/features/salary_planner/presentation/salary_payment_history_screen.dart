import 'package:day_one_budget/app/providers.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/price_display.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:day_one_budget/features/salary_planner/presentation/planner_panels.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_confirmation_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

class SalaryPaymentHistoryScreen extends ConsumerStatefulWidget {
  const SalaryPaymentHistoryScreen({super.key});

  @override
  ConsumerState<SalaryPaymentHistoryScreen> createState() =>
      _SalaryPaymentHistoryScreenState();
}

class _SalaryPaymentHistoryScreenState
    extends ConsumerState<SalaryPaymentHistoryScreen> {
  SalarySummary? _summary;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(() => _load(null));
  }

  Future<void> _load(String? cycleId) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final summary = await ref
          .read(salaryPlannerRepositoryProvider)
          .salarySummary(cycleId);
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(stringsProvider);
    ref.listen<int>(householdEpochProvider, (previous, next) {
      if (previous != next) _load(_summary?.cycle.id);
    });
    final summary = _summary;
    return Scaffold(
      appBar: AppBar(title: Text(strings.paymentHistory)),
      body: _loading && summary == null
          ? LoadingView(message: strings.loading)
          : _error != null && summary == null
              ? ErrorState(
                  title: strings.errorTitle,
                  message: _error.toString(),
                  retryLabel: strings.retry,
                  onRetry: () => _load(null),
                )
              : summary == null
                  ? const SizedBox.shrink()
                  : ListView(
                      key: const Key('salary-history-scroll'),
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                      children: [
                        CycleTimeline(
                          cycles: summary.timeline,
                          selectedId: summary.cycle.id,
                          onSelected: _load,
                        ),
                        const SizedBox(height: 16),
                        SalarySummaryCard(summary: summary, strings: strings),
                        const SizedBox(height: 16),
                        if (summary.payments.isEmpty)
                          SizedBox(
                            height: 220,
                            child: EmptyState(
                              key: const Key('salary-history-empty'),
                              title: strings.paymentHistory,
                              message: strings.noSalaryPayments,
                            ),
                          )
                        else
                          for (final payment in summary.payments) ...[
                            SalaryPaymentListItem(
                              payment: payment,
                              strings: strings,
                            ),
                            const SizedBox(height: 10),
                          ],
                      ],
                    ),
    );
  }
}

class SalaryPaymentListItem extends StatelessWidget {
  const SalaryPaymentListItem({
    required this.payment,
    required this.strings,
    super.key,
  });

  final SalaryPayment payment;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final method = switch (payment.paymentMethod) {
      SalaryPaymentMethod.bankTransfer => strings.bankTransfer,
      SalaryPaymentMethod.cash => strings.cashPayment,
      SalaryPaymentMethod.other => strings.otherMethod,
      null => strings.notSpecified,
    };
    final note = payment.notes;
    return AppCard(
      key: Key('salary-payment-${payment.id}'),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.emeraldTint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.south_west_rounded, color: AppColors.emeraldDark),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatDayMonthYear(payment.receivedDate),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(method, style: Theme.of(context).textTheme.bodySmall),
                if (payment.earnerName != null && payment.earnerName!.isNotEmpty)
                  Text(payment.earnerName!,
                      style: Theme.of(context).textTheme.bodySmall),
                if (note != null && note.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(note, style: Theme.of(context).textTheme.bodySmall),
                ],
              ],
            ),
          ),
          PriceDisplay(amount: payment.amount),
        ],
      ),
    );
  }
}
