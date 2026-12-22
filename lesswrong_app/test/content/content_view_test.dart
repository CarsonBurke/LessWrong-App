import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/content/content_highlight.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/content/widgets/content_block_view.dart';
import 'package:lesswrong_app/content/widgets/content_scope.dart';
import 'package:lesswrong_app/content/widgets/table_grid.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';

void main() {
  setUpAll(loadAppFonts);

  const width = 360.0;

  SelectedContent? selected;

  Future<void> pump(
    WidgetTester tester,
    String html, {
    double width = width,
    List<ContentHighlight> Function(ContentSearcher searcher)? highlights,
    ValueChanged<ContentHighlight>? onHighlightTap,
  }) {
    final document = ContentParser.parse(html);
    return tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        theme: AppTheme.build(AppPalette.light),
        home: Scaffold(
          body: SingleChildScrollView(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: Builder(
                  builder: (context) => ContentScope(
                    document: document,
                    theme: ContentTheme.of(context),
                    highlights:
                        highlights?.call(ContentSearcher(document)) ?? const [],
                    onHighlightTap: onHighlightTap,
                    child: SelectionArea(
                      onSelectionChanged: (content) => selected = content,
                      child: ContentBlocks(document.blocks),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Finder text(String text) => find.textContaining(text, findRichText: true);

  group('a table', () {
    testWidgets('fits the page by wrapping what is long', (tester) async {
      await pump(tester, '''
<table><tr><th>Org</th><th>Dollars per net weighted impact point (approximate; lower is better)</th></tr>
<tr><td>80,000 Hours</td><td>88</td></tr>
<tr><td>LessWrong 2.0</td><td>46</td></tr></table>''');
      expect(tester.getSize(find.byType(TableGrid)).width, width);
      // The short column is not made to wrap for the sake of the long one.
      expect(
        tester.getSize(text('80,000 Hours')).height,
        tester.getSize(text('88')).height,
      );
      expect(find.byType(ShaderMask), findsNothing);
    });

    testWidgets('scrolls, and shows it, when it cannot fit', (tester) async {
      final cells = [
        for (var i = 0; i < 12; i++) '<td>Measurement$i</td>',
      ].join();
      await pump(tester, '<table><tr>$cells</tr></table>');
      await tester.pump();
      expect(
        tester.getSize(find.byType(TableGrid)).width,
        greaterThan(width),
      );
      expect(find.byType(ShaderMask), findsOneWidget);
      await tester.dragFrom(
        tester.getTopLeft(find.byType(TableGrid)) + const Offset(200, 10),
        const Offset(-120, 0),
      );
      await tester.pump();
      expect(tester.getTopLeft(find.byType(TableGrid)).dx, lessThan(-50));
    });

    testWidgets('lets cells span columns and rows', (tester) async {
      await pump(tester, '''
<table><tr><th colspan="2">Type</th><th>Cost</th></tr>
<tr><td rowspan="2">Upkeep</td><td>Sales</td><td>240</td></tr>
<tr><td>Tax</td><td>300</td></tr></table>''');
      final cells = {
        for (final cell in tester.widgetList<TableGridCell>(
          find.byType(TableGridCell),
        ))
          (cell.row, cell.column): cell,
      };
      expect(cells.keys, {
        (0, 0),
        (0, 2),
        (1, 0),
        (1, 1),
        (1, 2),
        (2, 1),
        (2, 2),
      });
      double left(String cell) => tester.getTopLeft(text(cell)).dx;
      expect(left('Tax'), left('Sales'));
      expect(left('300'), left('Cost'));
      expect(left('Type'), left('Upkeep'));
      expect(
        tester.getSize(text('Type')).width,
        greaterThan(left('Sales') - left('Type')),
      );
    });

    testWidgets('sizes up formulas, pictures and tables in it', (tester) async {
      await pump(tester, r'''
<table><tr><td>Sum <span class="math-tex">\(\sum_i x_i\)</span></td>
<td><img src="https://a.example/a.png"></td>
<td><table><tr><td>Inner</td><td>table</td></tr></table></td>
<td><pre>code</pre><ul><li>item</li></ul></td></tr></table>''');
      expect(tester.takeException(), isNull);
      expect(find.byType(TableGrid), findsNWidgets(2));
    });
  });

  testWidgets('code wraps unless its shape matters', (tester) async {
    final line = 'word ' * 30;
    await pump(tester, '<pre>$line</pre>');
    final code = text('word word');
    final copy = find.byIcon(Icons.copy_rounded);
    expect(tester.getSize(code).width, lessThan(width));
    expect(
      tester.getRect(copy).bottom,
      lessThanOrEqualTo(tester.getRect(code).top),
    );
    await tester.tap(find.byIcon(Icons.wrap_text_rounded));
    await tester.pump();
    expect(tester.getSize(code).width, greaterThan(width));
  });
}
