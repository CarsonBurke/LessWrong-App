import 'package:flutter/material.dart';

/// A LessWrong compass that gently pulses while its accent colour fills.
class BrandedProgressIndicator extends StatefulWidget {
  const BrandedProgressIndicator({this.size = 52, super.key});

  final double size;

  @override
  State<BrandedProgressIndicator> createState() =>
      _BrandedProgressIndicatorState();
}

class _BrandedProgressIndicatorState extends State<BrandedProgressIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final progress = Curves.easeInOutCubic.transform(
              _controller.value,
            );
            final scale = 0.94 + (progress * 0.08);

            return Transform.scale(
              scale: scale,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _CompassMark(
                    assetName: isDark
                        ? 'assets/images/lesswrong_spinner_mark_white.png'
                        : 'assets/images/lesswrong_spinner_mark_transparent.png',
                    opacity: 0.24,
                  ),
                  ClipRect(
                    clipper: _RisingFillClipper(progress),
                    child: const _CompassMark(
                      assetName:
                          'assets/images/lesswrong_spinner_mark_green.png',
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _CompassMark extends StatelessWidget {
  const _CompassMark({required this.assetName, this.opacity = 1});

  final String assetName;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FractionallySizedBox(
        widthFactor: 0.72,
        heightFactor: 0.72,
        child: Opacity(
          opacity: opacity,
          child: Image.asset(
            assetName,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.high,
            excludeFromSemantics: true,
          ),
        ),
      ),
    );
  }
}

class _RisingFillClipper extends CustomClipper<Rect> {
  const _RisingFillClipper(this.progress);

  final double progress;

  @override
  Rect getClip(Size size) => Rect.fromLTRB(
    0,
    size.height * (1 - progress),
    size.width,
    size.height,
  );

  @override
  bool shouldReclip(covariant _RisingFillClipper oldClipper) =>
      progress != oldClipper.progress;
}
