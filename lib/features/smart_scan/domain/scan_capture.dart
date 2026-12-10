import 'dart:typed_data';

enum ScanImageSource { camera, gallery }

class PickedScanImage {
  const PickedScanImage(this.bytes);

  final Uint8List bytes;
}
