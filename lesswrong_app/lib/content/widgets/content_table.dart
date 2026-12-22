import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/content/widgets/content_block_view.dart';
import 'package:lesswrong_app/content/widgets/content_scope.dart';
import 'package:lesswrong_app/content/widgets/flow_text.dart';
import 'package:lesswrong_app/content/widgets/intrinsic_width_hint.dart';
import 'package:lesswrong_app/content/widgets/sideways_scroll.dart';
import 'package:lesswrong_app/content/widgets/table_grid.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart' hide TableCell;

/// A table, which scrolls sideways when it cannot be read at the width of the
/// page.
class ContentTable extends StatelessWidget {
  const ContentTable(this.table, {super.key});

  final TableBlock table;

  @override
  Widget build(BuildContext context) {
    final scope = ContentScope.of(context);
    final palette = scope.theme.palette;
    final caption = table.caption;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicWidthHint(
          width: 260,
          child: LayoutBuilder(
            builder: (context, constraints) => SidewaysScroll(
              child: scope.restyled(
                scope.theme.small,
                child: TableGrid(
                  viewportWidth: constraints.maxWidth,
                  borderColor: palette.outline,
                  headerColor: palette.surfaceMid,
                  children: _place(table.rows),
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

  /// Gives each cell the first free place in its row, as cells that span
  /// several rows take up places in the rows below.
  static List<TableGridCell> _place(List<List<TableCell>> rows) {
    final taken = [for (final _ in rows) <int>{}];
    final cells = <TableGridCell>[];
    for (final (row, content) in rows.indexed) {
      var column = 0;
      for (final cell in content) {
        while (taken[row].contains(column)) {
          column++;
        }
        final rowSpan = cell.rowSpan.clamp(1, rows.length - row);
        for (final below in taken.getRange(row, row + rowSpan)) {
          below.addAll([
            for (var across = 0; across < cell.columnSpan; across++)
              column + across,
          ]);
        }
        cells.add(
          TableGridCell(
            row: row,
            column: column,
            rowSpan: rowSpan,
            columnSpan: cell.columnSpan,
            isHeader: cell.isHeader,
            child: _Cell(cell),
          ),
        );
      }
    }
    return cells;
  }
}

class _Cell extends StatelessWidget {
  const _Cell(this.cell);

  final TableCell cell;

  @override
  Widget build(BuildContext context) {
    final scope = ContentScope.of(context);
    final content = Padding(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: ContentBlocks(cell.children),
    );
    if (!cell.isHeader) return content;
    return scope.restyled(
      scope.theme.copyWith(
        body: scope.theme.body.copyWith(fontWeight: FontWeight.w600),
      ),
      child: content,
    );
  }
}
