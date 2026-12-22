import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/content/widgets/content_block_view.dart';
import 'package:lesswrong_app/content/widgets/content_scope.dart';
import 'package:lesswrong_app/content/widgets/flow_text.dart';
import 'package:lesswrong_app/content/widgets/intrinsic_width_hint.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart' hide TableCell;

/// A table that scrolls sideways when it is wider than the page.
class ContentTable extends StatelessWidget {
  const ContentTable(this.table, {super.key});

  /// Text in a cell wraps beyond this width.
  static const _maxColumnWidth = 260.0;

  final TableBlock table;

  @override
  Widget build(BuildContext context) {
    final scope = ContentScope.of(context);
    final grid = _expandSpans(table.rows);
    final caption = table.caption;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicWidthHint(
          width: 260,
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: constraints.maxWidth),
                child: scope.restyled(
                  scope.theme.small,
                  child: Table(
                    defaultColumnWidth: const MinColumnWidth(
                      IntrinsicColumnWidth(flex: 1),
                      FixedColumnWidth(_maxColumnWidth),
                    ),
                    border: TableBorder.all(
                      color: scope.theme.palette.outline,
                      borderRadius: BorderRadius.circular(AppSpacing.xs),
                    ),
                    children: [
                      for (final row in grid)
                        TableRow(
                          children: [for (final cell in row) _Cell(cell)],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        if (caption != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: FlowText(
              caption,
              style: scope.theme.small.muted().body,
              align: ContentAlign.center,
            ),
          ),
      ],
    );
  }

  /// Flutter's table has no spanning cells, so a cell that spans several
  /// positions keeps the first and leaves the others blank.
  static List<List<TableCell?>> _expandSpans(List<List<TableCell>> rows) {
    final grid = [for (final _ in rows) <int, TableCell?>{}];
    var columns = 0;
    for (final (rowIndex, row) in rows.indexed) {
      var column = 0;
      for (final cell in row) {
        while (grid[rowIndex].containsKey(column)) {
          column++;
        }
        for (var down = 0; down < cell.rowSpan; down++) {
          if (rowIndex + down >= rows.length) break;
          for (var across = 0; across < cell.columnSpan; across++) {
            grid[rowIndex + down][column + across] = down == 0 && across == 0
                ? cell
                : null;
          }
        }
        column += cell.columnSpan;
      }
      if (column > columns) columns = column;
    }
    return [
      for (final row in grid)
        [for (var column = 0; column < columns; column++) row[column]],
    ];
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.cell);

  final TableCell? cell;

  @override
  Widget build(BuildContext context) {
    final cell = this.cell;
    if (cell == null) return const SizedBox.shrink();
    final scope = ContentScope.of(context);
    final content = Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: ContentBlocks(cell.children),
    );
    if (!cell.isHeader) return content;
    return ColoredBox(
      color: scope.theme.palette.surfaceMid,
      child: scope.restyled(
        scope.theme.copyWith(
          body: scope.theme.body.copyWith(fontWeight: FontWeight.w600),
        ),
        child: content,
      ),
    );
  }
}
