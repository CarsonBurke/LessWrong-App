import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A [SliverToBoxAdapter] that can grow, shrink, come and go without moving
/// what the reader is looking at further down.
class SliverSteadyBox extends SingleChildRenderObjectWidget {
  const SliverSteadyBox({super.child, super.key});

  @override
  RenderSliverSteadyBox createRenderObject(BuildContext context) =>
      RenderSliverSteadyBox();
}

class RenderSliverSteadyBox extends RenderSliverToBoxAdapter {
  double? _extent;

  @override
  void performLayout() {
    super.performLayout();
    final before = _extent;
    final after = geometry!.scrollExtent;
    _extent = after;
    if (before == null || before == after) return;
    final scrolled = constraints.scrollOffset;
    if (scrolled <= 0 || scrolled < before) return;
    geometry = SliverGeometry(scrollOffsetCorrection: after - before);
  }
}
