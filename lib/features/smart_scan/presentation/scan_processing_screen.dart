import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/smart_scan/presentation/smart_scan_controller.dart';
import 'package:day_one_budget/features/smart_scan/presentation/smart_scan_providers.dart';
import 'package:day_one_budget/features/smart_scan/presentation/widgets/scan_processing_view.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class ScanProcessingScreen extends ConsumerStatefulWidget {
  const ScanProcessingScreen({super.key});

  @override
  ConsumerState<ScanProcessingScreen> createState() =>
      _ScanProcessingScreenState();
}

class _ScanProcessingScreenState extends ConsumerState<ScanProcessingScreen> {
  var _started = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _started) return;
      _started = true;
      final bytes = ref.read(smartScanControllerProvider).imageBytes;
      if (bytes == null) return;
      _analyze();
    });
  }

  Future<void> _analyze() async {
    await ref.read(smartScanControllerProvider.notifier).analyzePreview();
    if (!mounted) return;
    final next = ref.read(smartScanControllerProvider);
    if (next.result != null) context.go(RoutePaths.scanResult);
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(scanStringsProvider);
    final scan = ref.watch(smartScanControllerProvider);
    final bytes = scan.imageBytes;
    return Scaffold(
      appBar: AppBar(title: Text(strings.scanning)),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: bytes == null
            ? EmptyState(
                title: strings.noPhotoTitle,
                message: strings.noPhotoBody,
                actionLabel: strings.backToScan,
                onAction: () => context.go(RoutePaths.scan),
              )
            : scan.error != null
                ? ErrorState(
                    title: strings.scanFailed,
                    message: scan.error!,
                    retryLabel: strings.tryAgain,
                    onRetry: _analyze,
                  )
                : ScanProcessingView(
                    bytes: bytes,
                    message: strings.scanning,
                    caption: strings.oneProductShort,
                  ),
      ),
    );
  }
}
