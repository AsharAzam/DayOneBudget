import 'dart:typed_data';

import 'package:day_one_budget/app/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

class ScanProcessingView extends StatefulWidget {
  const ScanProcessingView({
    required this.bytes,
    required this.message,
    required this.caption,
    super.key,
  });

  final Uint8List bytes;
  final String message;
  final String caption;

  @override
  State<ScanProcessingView> createState() => _ScanProcessingViewState();
}

class _ScanProcessingViewState extends State<ScanProcessingView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      label: widget.message,
      child: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(28),
                  child: ColoredBox(
                    color: AppColors.navyDeep,
                    child: Image.memory(widget.bytes, fit: BoxFit.cover),
                  ),
                ),
                const ExcludeSemantics(child: _ScanCorners()),
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) {
                    return Align(
                      alignment: Alignment(0, -1 + (2 * _controller.value)),
                      child: child,
                    );
                  },
                  child: const ExcludeSemantics(
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: 18),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Color(0x0016A36A),
                              AppColors.emerald,
                              Color(0x0016A36A),
                            ],
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x6616A36A),
                              blurRadius: 16,
                            ),
                          ],
                        ),
                        child: SizedBox(height: 3, width: double.infinity),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Text(
            widget.message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.navy,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            widget.caption,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.emeraldDark,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

class _ScanCorners extends StatelessWidget {
  const _ScanCorners();

  @override
  Widget build(BuildContext context) {
    const border = BorderSide(color: AppColors.emerald, width: 3);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Stack(
        children: [
          for (final corner in const [
            Alignment.topLeft,
            Alignment.topRight,
            Alignment.bottomLeft,
            Alignment.bottomRight,
          ])
            Align(
              alignment: corner,
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  border: Border(
                    top: corner.y < 0 ? border : BorderSide.none,
                    bottom: corner.y > 0 ? border : BorderSide.none,
                    left: corner.x < 0 ? border : BorderSide.none,
                    right: corner.x > 0 ? border : BorderSide.none,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
