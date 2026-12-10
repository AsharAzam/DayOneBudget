import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/format/format.dart';
import 'package:day_one_budget/core/l10n/app_strings.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/price_display.dart';
import 'package:day_one_budget/core/widgets/status_badges.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/household_requests/presentation/request_style.dart';
import 'package:material_ui/material_ui.dart';

class RequestCard extends StatelessWidget {
  const RequestCard({
    required this.request,
    required this.strings,
    this.footer,
    this.onTap,
    super.key,
  });

  final PurchaseRequest request;
  final AppStrings strings;
  final Widget? footer;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _ProductThumb(),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(request.productName,
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 4),
                          Text(
                            '${strings.requestedQuantity}: ${_quantity(request)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 4),
                          PriceDisplay(amount: request.estimatedPrice),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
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
                const SizedBox(height: 10),
                Text(
                  '${strings.requestCreator}: ${request.requesterName}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                Text(
                  '${strings.neededBy} ${formatDayMonth(request.neededBy)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (request.aiExplanation.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    request.aiExplanation,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (footer != null) ...[
                  const SizedBox(height: 14),
                  footer!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductThumb extends StatelessWidget {
  const _ProductThumb();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      image: true,
      label: 'Product photo',
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            colors: [AppColors.navy, AppColors.navySoft],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: const Icon(Icons.shopping_bag_outlined, color: Colors.white),
      ),
    );
  }
}

String _quantity(PurchaseRequest request) {
  final amount = request.quantity == request.quantity.roundToDouble()
      ? request.quantity.round().toString()
      : request.quantity.toString();
  if (request.unit.trim().isEmpty) return amount;
  return '$amount ${request.unit.trim()}';
}
