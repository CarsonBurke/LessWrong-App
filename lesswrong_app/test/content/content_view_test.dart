import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/content/content_highlight.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/content/widgets/content_block_view.dart';
import 'package:lesswrong_app/content/widgets/content_scope.dart';
import 'package:lesswrong_app/content/widgets/margin_lines.dart';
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

  testWidgets('footnotes and brackets stay with their words', (tester) async {
    const html =
        'aaaa bbbb cccc dddd eeee ffff<span class="footnote-reference">'
        '<a href="#fnx">[12]</a></span>, gggg hhhh '
        r'(<span class="math-tex">\(x\)</span>), iiii jjjj';
    // Whatever the width, no line may start with the mark, comma or bracket.
    double lineOf(String part) {
      final box = tester.renderObject<RenderBox>(text(part).last);
      return box.localToGlobal(Offset(0, box.size.height)).dy;
    }

    for (var width = 90.0; width < 420; width += 9) {
      await pump(tester, '<p>$html</p>', width: width);
      final word = tester.renderObject<RenderParagraph>(text('ffff').last);
      expect(word.text.toPlainText(), 'ffff\uFFFC,');
      expect(
        (word.text as TextSpan).children!.single.style,
        (tester.renderObject<RenderParagraph>(text('aaaa')).text as TextSpan)
            .children!
            .single
            .style,
      );
      expect(
        word.size.height,
        lessThan(2 * word.preferredLineHeight),
        reason: 'one line at $width',
      );
      expect(text('(').last, isNot(text('ffff').last));
      expect(lineOf('('), greaterThanOrEqualTo(lineOf('ffff')));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('long formulas may still break', (tester) async {
    const sum = 'a_1 + a_2 + a_3 + a_4 + a_5 + a_6 + a_7 + a_8 + a_9';
    await pump(
      tester,
      '<p>Say (<span class="math-tex">\\($sum = $sum\\)</span>), then.</p>',
      width: 200,
    );
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(text('Say')).height,
      greaterThan(60),
    );
  });

  testWidgets('glued words are copied like any others', (tester) async {
    await pump(tester, '<p>Water is H<sub>2</sub>O, mostly.</p>');
    await tester.pump();
    tester
        .state<SelectionAreaState>(find.byType(SelectionArea))
        .selectableRegion
        .selectAll();
    await tester.pump();
    final copied = selected?.plainText;
    expect(copied, contains('H2O, mostly.'));
  });

  testWidgets('reactions are marked in the margin and can be tapped', (
    tester,
  ) async {
    final tapped = <String?>[];
    await pump(
      tester,
      '<p>One<sup>2</sup> two three four.</p><p>Five.</p>',
      highlights: (searcher) =>
          searcher.findQuote('three', HighlightKind.reaction),
      onHighlightTap: (highlight) => tapped.add(highlight.data),
    );
    final marked = tester.widget<MarginLines>(find.byType(MarginLines));
    final paragraph = tester.renderObject<RenderParagraph>(text('three').first);
    expect(
      marked.passages.single.textInside(paragraph.text.toPlainText()),
      'three',
    );
    final box = paragraph
        .getBoxesForSelection(
          TextSelection(
            baseOffset: marked.passages.single.start,
            extentOffset: marked.passages.single.end,
          ),
        )
        .single;
    await tester.tapAt(paragraph.localToGlobal(box.toRect().center));
    expect(tapped, ['three']);
  });

  testWidgets('a match in a footnote shows within a reaction', (tester) async {
    await pump(
      tester,
      '<p>One two<sup class="footnote-reference" id="fnref1" '
      'data-footnote-id="1"><a href="#fn1">[1]</a></sup> three.</p>'
      '<ol class="footnotes"><li id="fn1" data-footnote-id="1">'
      '<p>Hidden words</p></li></ol>',
      highlights: (searcher) => [
        ...searcher.findQuote('two three', HighlightKind.reaction),
        ...searcher.findAll('hidden', HighlightKind.search).expand((it) => it),
      ],
    );
    final marks = tester.widgetList<Text>(find.byType(Text));
    expect(
      marks.where((mark) => mark.style?.backgroundColor != null),
      hasLength(1),
    );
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
