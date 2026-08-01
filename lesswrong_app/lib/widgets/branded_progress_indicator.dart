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
        colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        child: Transform.scale(
          scale: 1.55,
          child: Image.asset(
            'assets/images/lesswrong_spinner_mark_transparent.png',
            fit: BoxFit.cover,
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
