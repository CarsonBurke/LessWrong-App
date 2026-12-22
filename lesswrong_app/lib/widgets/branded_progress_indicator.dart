import 'dart:math' as math;

import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// A LessWrong compass rose whose accent colour rises to fill it.
///
/// Drawn in vector form so it stays crisp at any size. With a [progress] the
/// green fill is pinned to that fraction, letting a pull gesture drive it;
/// without one the compass gently pulses while the fill cycles on its own.
class BrandedProgressIndicator extends StatefulWidget {
  const BrandedProgressIndicator({this.size = 52, this.progress, super.key})
    : assert(
        progress == null || (progress >= 0.0 && progress <= 1.0),
        'progress must be between 0 and 1',
      );

  final double size;

  /// How much of the compass is filled, from 0 (empty) to 1 (full), or
  /// `null` to animate the fill indeterminately.
  final double? progress;

  @override
  State<BrandedProgressIndicator> createState() =>
      _BrandedProgressIndicatorState();
}

class _BrandedProgressIndicatorState extends State<BrandedProgressIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void initState() {
    super.initState();
    if (widget.progress == null) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(BrandedProgressIndicator oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.progress == null && oldWidget.progress != null) {
      _controller.repeat(reverse: true);
    } else if (widget.progress != null && oldWidget.progress == null) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final onSurface = Theme.of(context).colorScheme.onSurface;
    final base = CompassMarkPainter(
      light: onSurface.withValues(alpha: 0.14),
      dark: onSurface.withValues(alpha: 0.28),
    );
    final fill = CompassMarkPainter(
      light: AppPalette.brand,
      dark: Color.lerp(AppPalette.brand, Colors.black, 0.35)!,
    );

    return RepaintBoundary(
      child: SizedBox.square(
        dimension: widget.size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final progress =
                widget.progress ??
                Curves.easeInOutCubic.transform(_controller.value);
            final scale = widget.progress == null
                ? 0.94 + (progress * 0.08)
                : 1.0;

            return Transform.scale(
              scale: scale,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(painter: base),
                  ClipRect(
                    clipper: _RisingFillClipper(progress),
                    child: CustomPaint(painter: fill),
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

/// Paints an eight-point compass rose with each point split into a [light]
/// and a [dark] facet.
@visibleForTesting
class CompassMarkPainter extends CustomPainter {
  const CompassMarkPainter({required this.light, required this.dark});

  final Color light;
  final Color dark;

  /// Fraction of the radius the shorter, diagonal points reach.
  static const _diagonalReach = 0.58;

  /// Fraction of the radius at which neighbouring points meet.
  static const _junctionReach = 0.16;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final lightPaint = Paint()..color = light;
    final darkPaint = Paint()..color = dark;

    Offset onCircle(double angle, double reach) =>
        centre + Offset(math.cos(angle), math.sin(angle)) * (radius * reach);

    for (var point = 0; point < 8; point++) {
      final angle = point * math.pi / 4 - math.pi / 2;
      final tip = onCircle(angle, point.isEven ? 1 : _diagonalReach);
      final before = onCircle(angle - math.pi / 8, _junctionReach);
      final after = onCircle(angle + math.pi / 8, _junctionReach);

      canvas
        ..drawPath(_facet(tip, before, centre), lightPaint)
        ..drawPath(_facet(tip, after, centre), darkPaint);
    }
  }

  Path _facet(Offset tip, Offset junction, Offset centre) => Path()
    ..moveTo(tip.dx, tip.dy)
    ..lineTo(junction.dx, junction.dy)
    ..lineTo(centre.dx, centre.dy)
    ..close();

  @override
  bool shouldRepaint(covariant CompassMarkPainter oldDelegate) =>
      light != oldDelegate.light || dark != oldDelegate.dark;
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

/// The compass, standing still.
class CompassMark extends StatelessWidget {
  const CompassMark({this.size = 24, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: CompassMarkPainter(
        light: AppPalette.brand,
        dark: Color.lerp(AppPalette.brand, Colors.black, 0.35)!,
      ),
    ),
  );
}
