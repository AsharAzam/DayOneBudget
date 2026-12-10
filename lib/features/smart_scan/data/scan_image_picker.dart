import 'package:day_one_budget/features/smart_scan/domain/scan_capture.dart';
import 'package:image_picker/image_picker.dart';

abstract class ScanImagePicker {
  Future<PickedScanImage?> pick(ScanImageSource source);
}

class PluginScanImagePicker implements ScanImagePicker {
  PluginScanImagePicker([ImagePicker? picker]) : _picker = picker ?? ImagePicker();

  final ImagePicker _picker;

  @override
  Future<PickedScanImage?> pick(ScanImageSource source) async {
    final file = await _picker.pickImage(
      source: source == ScanImageSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: 2000,
      imageQuality: 85,
    );
    if (file == null) return null;
    return PickedScanImage(await file.readAsBytes());
  }
}
