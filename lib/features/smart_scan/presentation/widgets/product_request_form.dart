import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/core/widgets/secondary_button.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/smart_scan/domain/product_request_rules.dart';
import 'package:day_one_budget/features/smart_scan/domain/scan_priority.dart';
import 'package:day_one_budget/features/smart_scan/presentation/scan_strings.dart';
import 'package:material_ui/material_ui.dart';

class ProductRequestForm extends StatelessWidget {
  const ProductRequestForm({
    required this.strings,
    required this.name,
    required this.brand,
    required this.packageSize,
    required this.quantity,
    required this.unit,
    required this.stock,
    required this.price,
    required this.note,
    required this.category,
    required this.priority,
    required this.neededByLabel,
    required this.dateConfirmed,
    required this.quantityConfirmed,
    required this.priceConfirmed,
    required this.priceWasUncertain,
    required this.stockWasUncertain,
    required this.issues,
    required this.submitting,
    required this.onCategory,
    required this.onPriority,
    required this.onPickDate,
    required this.onDateConfirmed,
    required this.onQuantityConfirmed,
    required this.onPriceConfirmed,
    required this.onSubmit,
    super.key,
  });

  static const confirmDateKey = Key('confirm-needed-by');
  static const confirmQuantityKey = Key('confirm-quantity');
  static const confirmPriceKey = Key('confirm-price');
  static const quantityKey = Key('request-quantity');
  static const priceKey = Key('request-price');
  static const submitKey = Key('submit-scan-request');

  final ScanStrings strings;
  final TextEditingController name;
  final TextEditingController brand;
  final TextEditingController packageSize;
  final TextEditingController quantity;
  final TextEditingController unit;
  final TextEditingController stock;
  final TextEditingController price;
  final TextEditingController note;
  final ExpenseCategory category;
  final RequestPriority priority;
  final String neededByLabel;
  final bool dateConfirmed;
  final bool quantityConfirmed;
  final bool priceConfirmed;
  final bool priceWasUncertain;
  final bool stockWasUncertain;
  final List<ProductRequestIssue> issues;
  final bool submitting;
  final ValueChanged<ExpenseCategory> onCategory;
  final ValueChanged<RequestPriority> onPriority;
  final VoidCallback onPickDate;
  final ValueChanged<bool> onDateConfirmed;
  final ValueChanged<bool> onQuantityConfirmed;
  final ValueChanged<bool> onPriceConfirmed;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTextField(controller: name, label: strings.productName),
        const SizedBox(height: 12),
        AppTextField(controller: brand, label: strings.brand),
        const SizedBox(height: 12),
        Text(strings.category, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in ExpenseCategory.values)
              ChoiceChip(
                label: Text(strings.categoryLabel(item)),
                selected: item == category,
                selectedColor: AppColors.emeraldTint,
                onSelected: (_) => onCategory(item),
              ),
          ],
        ),
        const SizedBox(height: 12),
        AppTextField(controller: packageSize, label: strings.packageSize),
        const SizedBox(height: 12),
        KeyedSubtree(
          key: quantityKey,
          child: AppTextField(
            controller: quantity,
            label: strings.suggestedQuantity,
            keyboardType: TextInputType.number,
          ),
        ),
        const SizedBox(height: 12),
        AppTextField(controller: unit, label: strings.unit),
        const SizedBox(height: 12),
        AppTextField(controller: stock, label: strings.stockEstimate),
        const SizedBox(height: 6),
        Text(
          stockWasUncertain ? strings.stockUncertainNote : strings.stockDisclaimer,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: stockWasUncertain ? AppColors.warning : AppColors.muted,
              ),
        ),
        const SizedBox(height: 12),
        Text(strings.priority, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in ScanPriorities.choices)
              ChoiceChip(
                label: Text(strings.scanPriority(item)),
                selected: item == priority,
                selectedColor: AppColors.emeraldTint,
                onSelected: (_) => onPriority(item),
              ),
          ],
        ),
        const SizedBox(height: 12),
        KeyedSubtree(
          key: priceKey,
          child: AppTextField(
            controller: price,
            label: priceWasUncertain ? strings.suggestedPrice : strings.estimatedPrice,
            keyboardType: TextInputType.number,
            prefixText: 'Rs ',
          ),
        ),
        if (priceWasUncertain) ...[
          const SizedBox(height: 6),
          Text(
            strings.priceFormNote,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.warning,
                ),
          ),
        ],
        const SizedBox(height: 12),
        SecondaryButton(
          label: neededByLabel,
          icon: Icons.event_rounded,
          onPressed: onPickDate,
        ),
        const SizedBox(height: 8),
        AppTextField(controller: note, label: strings.note, maxLines: 3),
        const SizedBox(height: 8),
        CheckboxListTile(
          key: confirmDateKey,
          value: dateConfirmed,
          onChanged: (value) => onDateConfirmed(value ?? false),
          title: Text(strings.confirmDate),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
        ),
        CheckboxListTile(
          key: confirmQuantityKey,
          value: quantityConfirmed,
          onChanged: (value) => onQuantityConfirmed(value ?? false),
          title: Text(strings.confirmQuantity),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
        ),
        CheckboxListTile(
          key: confirmPriceKey,
          value: priceConfirmed,
          onChanged: (value) => onPriceConfirmed(value ?? false),
          title: Text(strings.confirmPrice),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
        ),
        if (issues.isNotEmpty) ...[
          const SizedBox(height: 8),
          Semantics(
            liveRegion: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final issue in issues)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      strings.issue(issue),
                      style: const TextStyle(color: AppColors.danger),
                    ),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        PrimaryButton(
          key: submitKey,
          label: strings.submitRequest,
          loading: submitting,
          onPressed: onSubmit,
        ),
      ],
    );
  }
}

String formatScanQuantity(double value) {
  if (value == value.roundToDouble()) return value.round().toString();
  return value.toString();
}

String formatScanDate(DateTime date, String label) =>
    '$label: ${formatDayMonth(date)}';
