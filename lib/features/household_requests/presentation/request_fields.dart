import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/domain/expense_category.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/widgets/app_text_field.dart';
import 'package:day_one_budget/core/widgets/secondary_button.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:material_ui/material_ui.dart';

class RequestFormFields extends StatelessWidget {
  const RequestFormFields({
    required this.strings,
    required this.name,
    required this.price,
    required this.note,
    required this.category,
    required this.priority,
    required this.neededByLabel,
    required this.onCategory,
    required this.onPriority,
    required this.onPickDate,
    super.key,
  });

  final AppStrings strings;
  final TextEditingController name;
  final TextEditingController price;
  final TextEditingController note;
  final ExpenseCategory category;
  final RequestPriority priority;
  final String neededByLabel;
  final ValueChanged<ExpenseCategory> onCategory;
  final ValueChanged<RequestPriority> onPriority;
  final VoidCallback onPickDate;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTextField(controller: name, label: strings.productName),
        const SizedBox(height: 12),
        AppTextField(
          controller: price,
          label: strings.estimatedPrice,
          keyboardType: TextInputType.number,
          prefixText: 'Rs ',
        ),
        const SizedBox(height: 12),
        AppTextField(controller: note, label: strings.noteLabel, maxLines: 3),
        const SizedBox(height: 16),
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
        const SizedBox(height: 16),
        Text(strings.priority, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final item in RequestPriority.values)
              ChoiceChip(
                label: Text(strings.priorityLabel(item)),
                selected: item == priority,
                selectedColor: AppColors.emeraldTint,
                onSelected: (_) => onPriority(item),
              ),
          ],
        ),
        const SizedBox(height: 16),
        SecondaryButton(
          label: neededByLabel,
          icon: Icons.event_rounded,
          onPressed: onPickDate,
        ),
      ],
    );
  }
}
