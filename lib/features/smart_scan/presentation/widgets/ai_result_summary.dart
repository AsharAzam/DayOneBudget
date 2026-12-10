import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/price_display.dart';
import 'package:day_one_budget/features/smart_scan/domain/ai_product_result.dart';
import 'package:day_one_budget/features/smart_scan/presentation/scan_strings.dart';
import 'package:material_ui/material_ui.dart';

class AiResultSummary extends StatelessWidget {
  const AiResultSummary({
    required this.result,
    required this.strings,
    super.key,
  });

  final AiProductResult result;
  final ScanStrings strings;

  @override
  Widget build(BuildContext context) {
    final percent = (result.confidence * 100).round().clamp(0, 100);
    final uncertain = result.uncertainFields.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(result.productName, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 6),
        Text(result.rationale, style: Theme.of(context).textTheme.bodyMedium),
        const SizedBox(height: 14),
        Semantics(
          label: strings.confidenceLine(percent),
          value: '$percent%',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: result.confidence.clamp(0, 1).toDouble(),
              minHeight: 8,
              backgroundColor: AppColors.line,
              color: AppColors.emerald,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          strings.confidenceLine(percent),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (uncertain.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(strings.needsReview, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final field in uncertain)
                Chip(
                  label: Text(strings.fieldLabel(field)),
                  backgroundColor: AppColors.warningTint,
                  side: BorderSide.none,
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        AppCard(
          child: Column(
            children: [
              _Fact(label: strings.brand, value: result.brand),
              _Fact(
                label: strings.category,
                value: strings.categoryLabel(result.category),
              ),
              _Fact(label: strings.packageSize, value: result.packageSize),
              _Fact(
                label: strings.suggestedQuantity,
                value: _quantity(result.suggestedQuantity),
              ),
              _Fact(label: strings.unit, value: result.unit),
              _Fact(
                label: strings.priority,
                value: strings.scanPriority(result.priority),
              ),
              _StockFact(result: result, strings: strings),
              _PriceFact(result: result, strings: strings),
            ],
          ),
        ),
      ],
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value.isEmpty ? '—' : value,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ],
      ),
    );
  }
}

class _PriceFact extends StatelessWidget {
  const _PriceFact({required this.result, required this.strings});

  final AiProductResult result;
  final ScanStrings strings;

  @override
  Widget build(BuildContext context) {
    final uncertain = result.priceUncertain;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            uncertain ? strings.suggestedPrice : strings.estimatedPrice,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 4),
          PriceDisplay(
            amount: result.estimatedPrice,
            emphasis: uncertain ? PriceEmphasis.subtle : PriceEmphasis.large,
          ),
          if (uncertain) ...[
            const SizedBox(height: 4),
            Text(
              strings.priceUncertainNote,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.warning,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _StockFact extends StatelessWidget {
  const _StockFact({required this.result, required this.strings});

  final AiProductResult result;
  final ScanStrings strings;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(strings.stockEstimate, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          Text(
            result.stockEstimate.isEmpty ? '—' : result.stockEstimate,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: result.stockUncertain ? AppColors.muted : AppColors.navy,
                ),
          ),
          if (result.stockUncertain) ...[
            const SizedBox(height: 4),
            Text(
              strings.stockUncertainNote,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.warning,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

String _quantity(double value) {
  if (value == value.roundToDouble()) return value.round().toString();
  return value.toString();
}
