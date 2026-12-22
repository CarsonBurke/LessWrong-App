import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Lays out a table for a narrow page: columns share the width according to
/// what they hold, and cells may span several columns or rows.
///
/// It is as wide as [viewportWidth] whenever its text can be read at that
/// width, and wider only when it cannot.
class TableGrid extends MultiChildRenderObjectWidget {
  const TableGrid({
    required this.viewportWidth,
    required this.borderColor,
    required this.headerColor,
    required List<TableGridCell> super.children,
    super.key,
  });

  final double viewportWidth;
  final Color borderColor;
  final Color headerColor;

  @override
  RenderObject createRenderObject(BuildContext context) => RenderTableGrid(
    viewportWidth: viewportWidth,
    borderColor: borderColor,
    headerColor: headerColor,
  );

  @override
  void updateRenderObject(BuildContext context, RenderTableGrid renderObject) =>
      renderObject
        ..viewportWidth = viewportWidth
        ..borderColor = borderColor
        ..headerColor = headerColor;
}

/// Says where in a [TableGrid] its child goes.
class TableGridCell extends ParentDataWidget<TableGridParentData> {
  const TableGridCell({
    required this.row,
    required this.column,
    required super.child,
    this.rowSpan = 1,
    this.columnSpan = 1,
    this.isHeader = false,
    super.key,
  });

  final int row;
  final int column;
  final int rowSpan;
  final int columnSpan;
  final bool isHeader;

  @override
  void applyParentData(RenderObject renderObject) {
    final data = renderObject.parentData! as TableGridParentData;
    if (data.row == row &&
        data.column == column &&
        data.rowSpan == rowSpan &&
        data.columnSpan == columnSpan &&
        data.isHeader == isHeader) {
      return;
    }
    data
      ..row = row
      ..column = column
      ..rowSpan = rowSpan
      ..columnSpan = columnSpan
      ..isHeader = isHeader;
    renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => TableGrid;
}

class TableGridParentData extends ContainerBoxParentData<RenderBox> {
  int row = 0;
  int column = 0;
  int rowSpan = 1;
  int columnSpan = 1;
  bool isHeader = false;

  int get lastRow => row + rowSpan - 1;
  int get lastColumn => column + columnSpan - 1;
}

class RenderTableGrid extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, TableGridParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, TableGridParentData> {
  RenderTableGrid({
    required this._viewportWidth,
    required this._borderColor,
    required this._headerColor,
  });

  /// No cell should be wrapped into many more lines than this to make the
  /// table fit.
  static const _comfortableLines = 8;

  /// The most that is asked for the sake of [_comfortableLines], and the most
  /// a single long word may demand.
  static const _comfortableWidth = 200.0;

  static const _radius = Radius.circular(4);

  double get viewportWidth => _viewportWidth;
  double _viewportWidth;
  set viewportWidth(double value) {
    if (value == _viewportWidth) return;
    _viewportWidth = value;
    markNeedsLayout();
  }

  Color get borderColor => _borderColor;
  Color _borderColor;
  set borderColor(Color value) {
    if (value == _borderColor) return;
    _borderColor = value;
    markNeedsPaint();
  }

  Color get headerColor => _headerColor;
  Color _headerColor;
  set headerColor(Color value) {
    if (value == _headerColor) return;
    _headerColor = value;
    markNeedsPaint();
  }

  /// Where columns and rows begin, and finally where the last one ends.
  List<double> _columnEdges = const [0];
  List<double> _rowEdges = const [0];

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! TableGridParentData) {
      child.parentData = TableGridParentData();
    }
  }

  Iterable<(RenderBox, TableGridParentData)> get _cells sync* {
    var child = firstChild;
    while (child != null) {
      final data = child.parentData! as TableGridParentData;
      yield (child, data);
      child = data.nextSibling;
    }
  }

  /// The least each column can do with, and what it would like.
  ({List<double> least, List<double> most}) _measureColumns() {
    var columns = 0;
    for (final (_, cell) in _cells) {
      columns = math.max(columns, cell.lastColumn + 1);
    }
    final least = List<double>.filled(columns, 0);
    final most = List<double>.filled(columns, 0);
    final spanning = <(double, double, TableGridParentData)>[];
    for (final (child, cell) in _cells) {
      final wanted = child.getMaxIntrinsicWidth(double.infinity);
      final readable = math.max(
        child.getMinIntrinsicWidth(double.infinity),
        wanted / _comfortableLines,
      );
      final needed = math.min(readable, _comfortableWidth);
      if (cell.columnSpan > 1) {
        spanning.add((needed, wanted, cell));
        continue;
      }
      least[cell.column] = math.max(least[cell.column], needed);
      most[cell.column] = math.max(most[cell.column], wanted);
    }
    // What spans several columns only widens them if they fall short together.
    for (final (needed, wanted, cell) in spanning) {
      _widen(least, cell.column, cell.columnSpan, needed);
      _widen(most, cell.column, cell.columnSpan, wanted);
    }
    for (var column = 0; column < columns; column++) {
      most[column] = math.max(most[column], least[column]);
    }
    return (least: least, most: most);
  }

  /// Makes [count] neighbours big enough for something that spans them, the
  /// larger ones more so. Those that hold nothing stay closed.
  static void _widen(List<double> sizes, int start, int count, double needed) {
    final total = _sum(sizes.getRange(start, start + count));
    if (needed <= total) return;
    for (var index = start; index < start + count; index++) {
      sizes[index] = total == 0
          ? needed / count
          : sizes[index] * needed / total;
    }
  }

  static double _sum(Iterable<double> sizes) =>
      sizes.fold(0, (sum, size) => sum + size);

  List<double> _columnWidths() {
    final (:least, :most) = _measureColumns();
    final leastTotal = _sum(least);
    final mostTotal = _sum(most);
    if (mostTotal <= _viewportWidth) {
      if (mostTotal == 0) return most;
      return [for (final width in most) width * _viewportWidth / mostTotal];
    }
    if (leastTotal <= _viewportWidth) {
      return _shareOut(_viewportWidth, least: least, most: most);
    }
    // It has to scroll, so there is no reason left to be stingy.
    return [
      for (final (index, width) in most.indexed)
        math.max(least[index], math.min(width, _comfortableWidth)),
    ];
  }

  /// Gives every column the same, except to those that need more or want less.
  /// Short columns thus stay on one line, and the long ones do the wrapping.
  static List<double> _shareOut(
    double total, {
    required List<double> least,
    required List<double> most,
  }) {
    List<double> widths(double share) => [
      for (final (index, width) in least.indexed)
        share.clamp(width, most[index]),
    ];
    var (low, high) = (0.0, total);
    while (high - low > 0.1) {
      final middle = (low + high) / 2;
      if (_sum(widths(middle)) > total) {
        high = middle;
      } else {
        low = middle;
      }
    }
    final result = widths(low);
    result.last += total - _sum(result);
    return result;
  }

  static List<double> _edges(List<double> sizes) {
    var edge = 0.0;
    return [0, for (final size in sizes) edge += size];
  }

  @override
  void performLayout() {
    final columns = _columnEdges = _edges(_columnWidths());
    var rows = 0;
    for (final (_, cell) in _cells) {
      rows = math.max(rows, cell.lastRow + 1);
    }
    final heights = List<double>.filled(rows, 0);
    final spanning = <(double, TableGridParentData)>[];
    for (final (child, cell) in _cells) {
      child.layout(
        BoxConstraints.tightFor(
          width: columns[cell.lastColumn + 1] - columns[cell.column],
        ),
        parentUsesSize: true,
      );
      if (cell.rowSpan > 1) {
        spanning.add((child.size.height, cell));
      } else {
        heights[cell.row] = math.max(heights[cell.row], child.size.height);
      }
    }
    for (final (height, cell) in spanning) {
      _widen(heights, cell.row, cell.rowSpan, height);
    }
    _rowEdges = _edges(heights);
    for (final (_, cell) in _cells) {
      cell.offset = Offset(columns[cell.column], _rowEdges[cell.row]);
    }
    size = constraints.constrain(Size(columns.last, _rowEdges.last));
  }

  Rect _rectOf(TableGridParentData cell) => Rect.fromLTRB(
    _columnEdges[cell.column],
    _rowEdges[cell.row],
    _columnEdges[cell.lastColumn + 1],
    _rowEdges[cell.lastRow + 1],
  );

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final outline = RRect.fromRectAndRadius(
      (offset & size).deflate(0.5),
      _radius,
    );
    final line = Paint()
      ..color = _borderColor
      ..style = PaintingStyle.stroke;
    final fill = Paint()..color = _headerColor;
    canvas
      ..save()
      ..clipRRect(outline);
    for (final (_, cell) in _cells) {
      final rect = _rectOf(cell).shift(offset);
      if (cell.isHeader) canvas.drawRect(rect, fill);
      // Each cell draws the lines after it. The outline does the rest.
      canvas
        ..drawLine(rect.topRight, rect.bottomRight, line)
        ..drawLine(rect.bottomLeft, rect.bottomRight, line);
    }
    canvas
      ..restore()
      ..drawRRect(outline, line);
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);

  @override
  double computeMinIntrinsicWidth(double height) =>
      _sum(_measureColumns().least);

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _sum(_measureColumns().most);
}
