import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/price_display.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:day_one_budget/features/salary_planner/presentation/salary_status_badge.dart';
import 'package:material_ui/material_ui.dart';

class SalaryConfirmationCard extends StatelessWidget {
  const SalaryConfirmationCard({
    required this.summary,
    required this.strings,
    required this.canConfirm,
    required this.onConfirm,
    required this.onHistory,
    super.key,
  });

  final SalarySummary summary;
  final AppStrings strings;
  final bool canConfirm;
  final VoidCallback onConfirm;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final status = summary.status;
    final showConfirm =
        canConfirm && summary.isCurrent && status == SalaryReceiptStatus.notReceived;
    final showAdd =
        canConfirm && summary.isCurrent && status == SalaryReceiptStatus.partial;
    return Container(
      key: const Key('salary-confirmation-card'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [AppColors.navy, AppColors.navySoft],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Household reporting period',
                  key: const Key('household-salary-heading'),
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: Colors.white70),
                ),
              ),
              SalaryStatusBadge(
                status: status,
                strings: strings,
                onDark: true,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            strings.cycleRange(
              formatDayMonthYear(summary.cycle.start),
              formatDayMonthYear(summary.cycle.end),
            ),
            key: const Key('home-cycle-range'),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 16),
          _Line(
            label: 'Household expected',
            value: formatPkr(summary.expectedAmount),
          ),
          const SizedBox(height: 8),
          _Line(
            label: 'Household received',
            value: summary.totalReceived <= 0
                ? strings.notReceivedValue
                : formatPkr(summary.totalReceived),
            strong: true,
          ),
          const SizedBox(height: 8),
          _Line(
            label: 'Household pending',
            value: formatPkr(summary.pendingAmount),
          ),
          if (status == SalaryReceiptStatus.partial) ...[
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: summary.progress,
                minHeight: 8,
                backgroundColor: Colors.white24,
                color: AppColors.warning,
              ),
            ),
          ],
          if (status == SalaryReceiptStatus.received ||
              status == SalaryReceiptStatus.aboveExpected) ...[
            const SizedBox(height: 10),
            if (summary.latestReceivedDate != null)
              Text(
                strings.receivedOn(
                  formatDayMonthYear(summary.latestReceivedDate!),
                ),
                style: const TextStyle(color: Colors.white70),
              ),
          ],
          if (showConfirm || showAdd) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: FilledButton(
                key: const Key('salary-primary-action'),
                style: FilledButton.styleFrom(
                  backgroundColor: showConfirm
                      ? AppColors.warning
                      : AppColors.emerald,
                  foregroundColor:
                      showConfirm ? AppColors.navy : Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: onConfirm,
                child: Text(
                  showConfirm
                      ? strings.confirmSalaryReceived
                      : strings.addAnotherPayment,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
          const SizedBox(height: 4),
          TextButton(
            key: const Key('view-salary-history'),
            onPressed: onHistory,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: Text(strings.viewPaymentHistory),
          ),
        ],
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.label,
    required this.value,
    this.strong = false,
  });

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(label, style: const TextStyle(color: Colors.white70)),
        ),
        Text(
          value,
          style: TextStyle(
            color: Colors.white,
            fontWeight: strong ? FontWeight.w700 : FontWeight.w600,
            fontSize: strong ? 18 : 14,
          ),
        ),
      ],
    );
  }
}

class SalarySummaryCard extends StatelessWidget {
  const SalarySummaryCard({
    required this.summary,
    required this.strings,
    super.key,
  });

  final SalarySummary summary;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  strings.cycleRange(
                    formatDayMonthYear(summary.cycle.start),
                    formatDayMonthYear(summary.cycle.end),
                  ),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              SalaryStatusBadge(status: summary.status, strings: strings),
            ],
          ),
          const SizedBox(height: 12),
          _MoneyRow(
            label: strings.expectedSalary,
            amount: summary.expectedAmount,
          ),
          _MoneyRow(
            label: strings.totalReceived,
            amount: summary.totalReceived,
          ),
          _MoneyRow(
            label: strings.remainingExpected,
            amount: summary.pendingAmount,
          ),
          for (final earner in summary.earners) ...[
            const SizedBox(height: 6),
            Text(
              earner.active
                  ? earner.name
                  : '${earner.name} · ${strings.inactiveEarner}',
              key: Key('history-earner-${earner.memberId}'),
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

class _MoneyRow extends StatelessWidget {
  const _MoneyRow({required this.label, required this.amount});

  final String label;
  final int amount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          PriceDisplay(amount: amount, emphasis: PriceEmphasis.subtle),
        ],
      ),
    );
  }
}
