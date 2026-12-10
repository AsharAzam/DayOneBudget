import 'package:day_one_budget/app/router/route_paths.dart';
import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:day_one_budget/core/widgets/confirmation_dialog.dart';
import 'package:day_one_budget/core/widgets/primary_button.dart';
import 'package:day_one_budget/core/widgets/secondary_button.dart';
import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/smart_scan/domain/scan_capture.dart';
import 'package:day_one_budget/features/smart_scan/presentation/smart_scan_controller.dart';
import 'package:day_one_budget/features/smart_scan/presentation/smart_scan_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

class SmartScanScreen extends ConsumerStatefulWidget {
  const SmartScanScreen({super.key});

  static const cameraKey = Key('scan-camera');
  static const galleryKey = Key('scan-gallery');

  @override
  ConsumerState<SmartScanScreen> createState() => _SmartScanScreenState();
}

class _SmartScanScreenState extends ConsumerState<SmartScanScreen> {
  ScanImageSource? _busy;

  Future<void> _pick(ScanImageSource source) async {
    setState(() => _busy = source);
    final captured =
        await ref.read(smartScanControllerProvider.notifier).capture(source);
    if (!mounted) return;
    setState(() => _busy = null);
    if (captured) context.push(RoutePaths.scanPreview);
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(scanStringsProvider);
    final shell = ref.watch(stringsProvider);
    final scan = ref.watch(smartScanControllerProvider);
    final busy = _busy != null;
    return Scaffold(
      appBar: AppBar(title: Text(shell.scan)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          InfoBanner(message: strings.oneProduct),
          const SizedBox(height: 20),
          Container(
            height: 220,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [AppColors.navy, AppColors.navySoft],
              ),
            ),
            child: const Center(
              child: Icon(
                Icons.document_scanner_outlined,
                color: Colors.white,
                size: 72,
              ),
            ),
          ),
          if (scan.error != null) ...[
            const SizedBox(height: 16),
            Text(scan.error!, style: const TextStyle(color: AppColors.danger)),
          ],
          const SizedBox(height: 20),
          PrimaryButton(
            key: SmartScanScreen.cameraKey,
            label: strings.camera,
            icon: Icons.photo_camera_outlined,
            loading: _busy == ScanImageSource.camera,
            onPressed: busy ? null : () => _pick(ScanImageSource.camera),
          ),
          const SizedBox(height: 12),
          SecondaryButton(
            key: SmartScanScreen.galleryKey,
            label: strings.gallery,
            icon: Icons.photo_library_outlined,
            onPressed: busy ? null : () => _pick(ScanImageSource.gallery),
          ),
        ],
      ),
    );
  }
}
