import 'dart:typed_data';

import 'package:day_one_budget/core/errors/app_exception.dart';
import 'package:image/image.dart' as img;

abstract class ImageCompressor {
  Future<Uint8List> compress(Uint8List bytes);
}

class JpegImageCompressor implements ImageCompressor {
  const JpegImageCompressor({this.maxEdge = 1280, this.quality = 72});

  final int maxEdge;
  final int quality;

  @override
  Future<Uint8List> compress(Uint8List bytes) async {
    final decoded = img.decodeImage(bytes);
    if (decoded == null) {
      throw const ValidationException('This photo could not be read.');
    }
    final longest = decoded.width > decoded.height
        ? decoded.width
        : decoded.height;
    final prepared = longest <= maxEdge
        ? decoded
        : img.copyResize(
            decoded,
            width: longest == decoded.width
                ? maxEdge
                : (decoded.width * maxEdge / longest).round(),
            height: longest == decoded.height
                ? maxEdge
                : (decoded.height * maxEdge / longest).round(),
          );
    return img.encodeJpg(prepared, quality: quality);
  }
}
