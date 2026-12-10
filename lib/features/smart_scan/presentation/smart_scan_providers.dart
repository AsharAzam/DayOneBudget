import 'package:day_one_budget/features/language_settings/presentation/language_controller.dart';
import 'package:day_one_budget/features/smart_scan/data/image_compressor.dart';
import 'package:day_one_budget/features/smart_scan/data/scan_image_picker.dart';
import 'package:day_one_budget/features/smart_scan/presentation/scan_strings.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final scanImagePickerProvider = Provider<ScanImagePicker>(
  (ref) => PluginScanImagePicker(),
);

final imageCompressorProvider = Provider<ImageCompressor>(
  (ref) => const JpegImageCompressor(),
);

final scanStringsProvider = Provider<ScanStrings>((ref) {
  final settings = ref.watch(languageControllerProvider);
  return ScanStrings.resolve(
    appLanguage: settings.appLanguage,
    aiLanguage: settings.aiLanguage,
  );
});
