import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/widgets/price_display.dart';
import 'package:day_one_budget/core/widgets/product_image_card.dart';
import 'package:day_one_budget/core/widgets/status_badges.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/household_requests/presentation/request_style.dart';
import 'package:material_ui/material_ui.dart';

class RequestFacts extends StatelessWidget {
  const RequestFacts({
    required this.request,
    required this.strings,
    super.key,
  });

  final PurchaseRequest request;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final quantity = request.quantity == request.quantity.roundToDouble()
        ? request.quantity.round().toString()
        : request.quantity.toString();
    final quantityLabel = request.unit.trim().isEmpty
        ? quantity
        : '$quantity ${request.unit.trim()}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ProductImageCard(
          title: request.productName,
          subtitle: request.brand.isEmpty ? null : request.brand,
          badge: strings.statusLabel(request.status),
        ),
        const SizedBox(height: 16),
        Text(request.productName, style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            PriorityBadge(
              kind: priorityKindOf(request.priority),
              label: strings.priorityLabel(request.priority),
            ),
            RequestStatusBadge(
              kind: statusKindOf(request.status),
              label: strings.statusLabel(request.status),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _Row(label: strings.requestedQuantity, value: quantityLabel),
        _Row(
          label: strings.estimatedPrice,
          value: formatPkr(request.estimatedPrice),
        ),
        _Row(
          label: strings.neededBy,
          value: formatDayMonthYear(request.neededBy),
        ),
        _Row(label: strings.requestCreator, value: request.requesterName),
        const SizedBox(height: 8),
        Text(strings.aiExplanation, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        Text(
          request.aiExplanation.isEmpty
              ? strings.noAiExplanation
              : request.aiExplanation,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: request.aiExplanation.isEmpty
                    ? AppColors.muted
                    : AppColors.navy,
              ),
        ),
        const SizedBox(height: 8),
        PriceDisplay(
          amount: request.estimatedPrice,
          emphasis: PriceEmphasis.large,
        ),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ],
      ),
    );
  }
}
