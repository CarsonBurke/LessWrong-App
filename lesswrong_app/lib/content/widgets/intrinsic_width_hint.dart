import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Answers questions about natural size on behalf of a [child] that cannot.
///
/// Table columns are sized by asking each cell how wide it would like to be,
/// which anything built with a [LayoutBuilder] is unable to say.
class IntrinsicWidthHint extends SingleChildRenderObjectWidget {
  const IntrinsicWidthHint({
    required this.width,
    required super.child,
    super.key,
  });

  final double width;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderIntrinsicWidthHint(width);

  @override
  void updateRenderObject(
    BuildContext context,
    // The render object is private to this library.
    // ignore: library_private_types_in_public_api
    _RenderIntrinsicWidthHint renderObject,
  ) => renderObject.width = width;
}

class _RenderIntrinsicWidthHint extends RenderProxyBox {
  _RenderIntrinsicWidthHint(this._width);

  double _width;

  double get width => _width;
  set width(double value) {
    if (value == _width) return;
    _width = value;
    markNeedsLayout();
  }

  @override
  double computeMinIntrinsicWidth(double height) => _width / 2;

  @override
  double computeMaxIntrinsicWidth(double height) => _width;

  @override
  double computeMinIntrinsicHeight(double width) => 0;

  @override
  double computeMaxIntrinsicHeight(double width) => 0;

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      constraints.constrain(Size(_width, 0));

  @override
  double? computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => null;
}

/// Lets a formula sit in text whose size is asked for before it is laid out,
/// as happens in table cells and message bubbles.
///
/// The formulas can say how large they would be, but not where their baseline
/// would lie. A guess does: it is only used to size things up, and the real
/// layout asks again.
class DryBaselineHint extends SingleChildRenderObjectWidget {
  const DryBaselineHint({required super.child, super.key});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderDryBaselineHint();
}

class _RenderDryBaselineHint extends RenderProxyBox {
  @override
  double computeDryBaseline(
    BoxConstraints constraints,
    TextBaseline baseline,
  ) => getDryLayout(constraints).height * 0.75;
}
