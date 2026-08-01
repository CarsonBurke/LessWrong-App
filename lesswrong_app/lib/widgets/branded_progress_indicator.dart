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
    final colors = Theme.of(context).colorScheme;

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
                    color: colors.onSurface.withValues(alpha: 0.24),
                  ),
                  ClipRect(
                    clipper: _RisingFillClipper(progress),
                    child: _CompassMark(color: colors.primary),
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
  const _CompassMark({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: ColorFiltered(
        colorFilter: ColorFilter.matrix(_luminanceMask(color)),
        child: Transform.scale(
          scale: 1.55,
          child: Image.asset(
            'assets/images/lesswrong_spinner_mark.png',
            fit: BoxFit.cover,
            filterQuality: FilterQuality.high,
            excludeFromSemantics: true,
          ),
        ),
      ),
    );
  }
}

/// Treats the supplied logo's pale background as transparent while preserving
/// the antialiased black compass. Keeping this at render time means the exact
/// user-supplied mark remains the source asset.
List<double> _luminanceMask(Color color) {
  final argb = color.toARGB32();
  final alpha = ((argb >> 24) & 0xff) / 255;
  final red = (argb >> 16) & 0xff;
  final green = (argb >> 8) & 0xff;
  final blue = argb & 0xff;

  // Pixels with an average channel value of 245 become transparent, while
  // darker compass pixels quickly become opaque. This removes the flat cream
  // backdrop without softening the mark's fine points.
  const channelWeight = -2.0;
  const alphaOffset = 1470.0;
  return [
    0,
    0,
    0,
    0,
    red.toDouble(),
    0,
    0,
    0,
    0,
    green.toDouble(),
    0,
    0,
    0,
    0,
    blue.toDouble(),
    channelWeight * alpha,
    channelWeight * alpha,
    channelWeight * alpha,
    0,
    alphaOffset * alpha,
  ];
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
