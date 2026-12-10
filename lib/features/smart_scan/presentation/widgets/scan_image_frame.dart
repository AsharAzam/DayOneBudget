import 'dart:typed_data';

import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

class ScanImageFrame extends StatelessWidget {
  const ScanImageFrame({
    required this.bytes,
    required this.semanticLabel,
    this.height = 360,
    super.key,
  });

  final Uint8List bytes;
  final String semanticLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticLabel,
      image: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Container(
          height: height,
          width: double.infinity,
          color: AppColors.navyDeep,
          child: Image.memory(bytes, fit: BoxFit.cover),
        ),
      ),
    );
  }
}
