import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:material_ui/material_ui.dart';

enum PriceEmphasis { regular, large, subtle, inverted }

class PriceDisplay extends StatelessWidget {
  const PriceDisplay({
    required this.amount,
    this.emphasis = PriceEmphasis.regular,
    super.key,
  });

  final num amount;
  final PriceEmphasis emphasis;

  @override
  Widget build(BuildContext context) {
    final style = switch (emphasis) {
      PriceEmphasis.regular => Theme.of(context).textTheme.titleMedium,
      PriceEmphasis.large =>
        Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: AppColors.navy,
              fontWeight: FontWeight.w700,
            ),
      PriceEmphasis.subtle => Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: AppColors.muted,
          ),
      PriceEmphasis.inverted =>
        Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
    };
    return Text(formatPkr(amount), style: style);
  }
}
