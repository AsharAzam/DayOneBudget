import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/smart_scan/presentation/smart_scan_controller.dart';
import 'package:day_one_budget/features/smart_scan/presentation/smart_scan_providers.dart';
import 'package:day_one_budget/features/smart_scan/presentation/widgets/ai_result_summary.dart';
import 'package:day_one_budget/features/smart_scan/presentation/widgets/scan_image_frame.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class AiResultScreen extends ConsumerWidget {
  const AiResultScreen({super.key});

  static const continueKey = Key('scan-continue');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final strings = ref.watch(scanStringsProvider);
    final scan = ref.watch(smartScanControllerProvider);
    final result = scan.result;
    final bytes = scan.imageBytes;
    if (result == null) {
      return Scaffold(
        appBar: AppBar(title: Text(strings.resultTitle)),
        body: EmptyState(
          title: strings.noResultTitle,
          message: strings.noResultBody,
          actionLabel: strings.backToScan,
          onAction: () => context.go(RoutePaths.scan),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(strings.resultTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          if (bytes != null)
            ScanImageFrame(
              bytes: bytes,
              semanticLabel: strings.previewLabel,
              height: 280,
            ),
          const SizedBox(height: 16),
          AiResultSummary(result: result, strings: strings),
          const SizedBox(height: 16),
          PrimaryButton(
            key: continueKey,
            label: strings.continueToRequest,
            icon: Icons.edit_outlined,
            onPressed: () => context.push(RoutePaths.scanForm),
          ),
        ],
      ),
    );
  }
}
