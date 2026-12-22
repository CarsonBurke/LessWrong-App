import 'package:flutter/widgets.dart';

/// Scrolls [child] sideways where it is wider than the page, fading it out
/// towards the edges that hide more.
class SidewaysScroll extends StatefulWidget {
  const SidewaysScroll({required this.child, this.padding, super.key});

  final Widget child;
  final EdgeInsets? padding;

  @override
  State<SidewaysScroll> createState() => _SidewaysScrollState();
}

class _SidewaysScrollState extends State<SidewaysScroll> {
  static const _fade = 28.0;

  /// Keeps the scroll position when the fading comes or goes.
  final GlobalKey _content = GlobalKey();

  /// How much is hidden on each side.
  ({double before, double after}) _hidden = (before: 0, after: 0);

  bool _onMetrics(ScrollMetrics metrics, int depth) {
    // Something within that scrolls by itself.
    if (depth != 0) return false;
    final hidden = (
      before: metrics.extentBefore.clamp(0.0, _fade),
      after: metrics.extentAfter.clamp(0.0, _fade),
    );
    if (hidden != _hidden) setState(() => _hidden = hidden);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final (:before, :after) = _hidden;
    final content = SingleChildScrollView(
      key: _content,
      scrollDirection: Axis.horizontal,
      padding: widget.padding,
      child: widget.child,
    );
    const opaque = Color(0xFF000000);
    const clear = Color(0x00000000);
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (notification) =>
          _onMetrics(notification.metrics, notification.depth),
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (notification) =>
            _onMetrics(notification.metrics, notification.depth),
        child: before + after == 0
            ? content
            : ShaderMask(
                blendMode: BlendMode.dstIn,
                shaderCallback: (bounds) => LinearGradient(
                  colors: const [clear, opaque, opaque, clear],
                  stops: [
                    0,
                    before / bounds.width,
                    1 - after / bounds.width,
                    1,
                  ],
                ).createShader(bounds),
                child: content,
              ),
      ),
    );
  }
}
