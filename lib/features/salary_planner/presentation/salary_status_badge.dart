import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/features/salary_planner/domain/salary_payment.dart';
import 'package:material_ui/material_ui.dart';

class SalaryStatusBadge extends StatelessWidget {
  const SalaryStatusBadge({
    required this.status,
    required this.strings,
    this.onDark = false,
    super.key,
  });

  final SalaryReceiptStatus status;
  final AppStrings strings;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final (label, background, foreground) = switch (status) {
      SalaryReceiptStatus.notReceived => (
          strings.salaryNotReceived,
          onDark ? AppColors.warning : AppColors.warningTint,
          onDark ? AppColors.navy : const Color(0xFF8A5A12),
        ),
      SalaryReceiptStatus.partial => (
          strings.partiallyReceived,
          onDark ? AppColors.warning : AppColors.warningTint,
          onDark ? AppColors.navy : const Color(0xFF8A5A12),
        ),
      SalaryReceiptStatus.received => (
          strings.salaryReceived,
          onDark ? AppColors.emerald : AppColors.emeraldTint,
          onDark ? Colors.white : AppColors.emeraldDark,
        ),
      SalaryReceiptStatus.aboveExpected => (
          strings.aboveExpected,
          onDark ? AppColors.info : AppColors.infoTint,
          onDark ? AppColors.navy : AppColors.navy,
        ),
    };
    return Container(
      key: Key('salary-status-${status.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}
