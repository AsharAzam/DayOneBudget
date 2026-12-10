import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/price_display.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/core/widgets/secondary_button.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/core/widgets/status_badges.dart';
import 'package:day_one_budget/features/household_requests/domain/purchase_request.dart';
import 'package:day_one_budget/features/household_requests/presentation/request_style.dart';
import 'package:day_one_budget/features/smart_scan/presentation/smart_scan_controller.dart';
import 'package:day_one_budget/features/smart_scan/presentation/smart_scan_providers.dart';
import 'package:day_one_budget/features/smart_scan/presentation/widgets/scan_image_frame.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class ScanSuccessScreen extends ConsumerWidget {
  const ScanSuccessScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(scanStringsProvider);
    final scan = ref.watch(smartScanControllerProvider);
    final request = scan.submitted;
    if (request == null) {
      return Scaffold(
        appBar: AppBar(title: Text(strings.successTitle)),
        body: EmptyState(
          title: strings.noResultTitle,
          message: strings.noResultBody,
          actionLabel: strings.backToScan,
          onAction: () {
            ref.read(smartScanControllerProvider.notifier).reset();
            context.go(RoutePaths.scan);
          },
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(strings.successTitle),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          if (scan.imageBytes != null)
            ScanImageFrame(
              bytes: scan.imageBytes!,
              semanticLabel: request.productName,
              height: 220,
            ),
          const SizedBox(height: 16),
          Text(request.productName, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              RequestStatusBadge(
                kind: statusKindOf(RequestStatus.pending),
                label: strings.pendingApproval,
              ),
              PriorityBadge(
                kind: priorityKindOf(request.priority),
                label: strings.scanPriority(request.priority),
              ),
            ],
          ),
          const SizedBox(height: 12),
          PriceDisplay(amount: request.estimatedPrice, emphasis: PriceEmphasis.large),
          const SizedBox(height: 12),
          InfoBanner(message: strings.waitingForEarner),
          const SizedBox(height: 20),
          PrimaryButton(
            label: strings.viewRequests,
            icon: Icons.receipt_long_outlined,
            onPressed: () {
              ref.read(smartScanControllerProvider.notifier).reset();
              context.go(RoutePaths.requests);
            },
          ),
          const SizedBox(height: 12),
          SecondaryButton(
            label: strings.scanAnother,
            icon: Icons.document_scanner_outlined,
            onPressed: () {
              ref.read(smartScanControllerProvider.notifier).reset();
              context.go(RoutePaths.scan);
            },
          ),
        ],
      ),
    );
  }
}
