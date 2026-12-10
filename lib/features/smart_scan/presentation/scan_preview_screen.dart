import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/core/widgets/secondary_button.dart';
import 'package:day_one_budget/core/widgets/state_views.dart';
import 'package:day_one_budget/features/smart_scan/domain/scan_capture.dart';
import 'package:day_one_budget/features/smart_scan/presentation/smart_scan_controller.dart';
import 'package:day_one_budget/features/smart_scan/presentation/smart_scan_providers.dart';
import 'package:day_one_budget/features/smart_scan/presentation/widgets/scan_image_frame.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class ScanPreviewScreen extends ConsumerStatefulWidget {
  const ScanPreviewScreen({super.key});

  static const confirmKey = Key('scan-confirm');
  static const retakeKey = Key('scan-retake');
  static const cancelKey = Key('scan-cancel');

  @override
  ConsumerState<ScanPreviewScreen> createState() => _ScanPreviewScreenState();
}

class _ScanPreviewScreenState extends ConsumerState<ScanPreviewScreen> {
  bool _busy = false;

  Future<void> _retake(ScanImageSource source) async {
    setState(() => _busy = true);
    final captured =
        await ref.read(smartScanControllerProvider.notifier).capture(source);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!captured && context.canPop()) context.pop();
  }

  void _cancel() {
    ref.read(smartScanControllerProvider.notifier).reset();
    context.go(RoutePaths.scan);
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(scanStringsProvider);
    final bytes = ref.watch(smartScanControllerProvider).imageBytes;
    final source =
        ref.watch(smartScanControllerProvider).source ?? ScanImageSource.camera;
    return Scaffold(
      appBar: AppBar(title: Text(strings.previewTitle)),
      body: bytes == null
          ? EmptyState(
              title: strings.noPhotoTitle,
              message: strings.noPhotoBody,
              actionLabel: strings.backToScan,
              onAction: () => context.go(RoutePaths.scan),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              children: [
                ScanImageFrame(
                  bytes: bytes,
                  semanticLabel: strings.previewLabel,
                  height: _previewHeight(context),
                ),
                const SizedBox(height: 16),
                PrimaryButton(
                  key: ScanPreviewScreen.confirmKey,
                  label: strings.confirmPhoto,
                  icon: Icons.check_rounded,
                  onPressed: _busy
                      ? null
                      : () => context.push(RoutePaths.scanProcessing),
                ),
                const SizedBox(height: 12),
                SecondaryButton(
                  key: ScanPreviewScreen.retakeKey,
                  label: strings.retake,
                  icon: Icons.cameraswitch_outlined,
                  onPressed: _busy ? null : () => _retake(source),
                ),
                const SizedBox(height: 12),
                SecondaryButton(
                  key: ScanPreviewScreen.cancelKey,
                  label: strings.cancel,
                  onPressed: _busy ? null : _cancel,
                ),
              ],
            ),
    );
  }
}

double _previewHeight(BuildContext context) {
  final raw = MediaQuery.sizeOf(context).height * 0.46;
  if (raw < 240) return 240;
  if (raw > 460) return 460;
  return raw;
}
