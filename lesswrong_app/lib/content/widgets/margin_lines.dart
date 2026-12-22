import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Marks passages of the paragraph in [child] with a line in the margin.
class MarginLines extends SingleChildRenderObjectWidget {
  const MarginLines({
    required this.passages,
    required this.color,
    required super.child,
    super.key,
  });

  /// In the paragraph's own characters.
  final List<TextRange> passages;
  final Color color;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMarginLines(passages, color);

  @override
  void updateRenderObject(
    BuildContext context,
    // The render object is private to this library.
    // ignore: library_private_types_in_public_api
    _RenderMarginLines renderObject,
  ) => renderObject
    ..passages = passages
    ..color = color;
}

class _RenderMarginLines extends RenderProxyBox {
  _RenderMarginLines(this._passages, this._color);

  static const _gap = 7.0;
  static const _thickness = 3.0;

  List<TextRange> get passages => _passages;
  List<TextRange> _passages;
  set passages(List<TextRange> value) {
    if (value == _passages) return;
    _passages = value;
    markNeedsPaint();
  }

  Color get color => _color;
  Color _color;
  set color(Color value) {
    if (value == _color) return;
    _color = value;
    markNeedsPaint();
  }

  RenderParagraph? get _paragraph {
    RenderParagraph? found;
    void visit(RenderObject object) {
      if (found != null) return;
      if (object is RenderParagraph) {
        found = object;
      } else {
        object.visitChildren(visit);
      }
    }

    visitChildren(visit);
    return found;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final paragraph = _paragraph;
    if (paragraph == null) return;
    final origin =
        offset + paragraph.localToGlobal(Offset.zero, ancestor: this);
    final paint = Paint()..color = _color;
    for (final passage in _passages) {
      final lines = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: passage.start, extentOffset: passage.end),
      );
      if (lines.isEmpty) continue;
      var top = lines.first.top;
      var bottom = lines.first.bottom;
      for (final line in lines) {
        if (line.top < top) top = line.top;
        if (line.bottom > bottom) bottom = line.bottom;
      }
      context.canvas.drawRRect(
        RRect.fromLTRBR(
          offset.dx + size.width + _gap,
          origin.dy + top,
          offset.dx + size.width + _gap + _thickness,
          origin.dy + bottom,
          const Radius.circular(_thickness / 2),
        ),
        paint,
      );
    }
  }
}
