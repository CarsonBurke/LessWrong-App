import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/content/content_highlight.dart';
import 'package:lesswrong_app/content/content_parser.dart';

void main() {
  final document = ContentParser.parse(
    '<p>The map is <em>not</em> the “territory” — maps aren’t.</p>'
    '<p>A Map again.</p>',
  );
  final searcher = ContentSearcher(document);

  String textOf(ContentHighlight highlight) => document
      .flows[highlight.flow]
      .flow
      .plainText
      .substring(highlight.start, highlight.end);

  test('finds text whatever its case and formatting', () {
    final matches = searcher.findAll('map', HighlightKind.search);
    expect(matches.map((match) => textOf(match.single)), ['map', 'map', 'Map']);
    expect(
      searcher
          .findAll('IS NOT THE', HighlightKind.search)
          .map((match) => textOf(match.single)),
      ['is not the'],
    );
  });

  test('can keep to whole words', () {
    expect(
      searcher
          .findAll('map', HighlightKind.term, wholeWords: true)
          .map((match) => match.single.flow),
      [0, 1],
    );
  });

  test('finds quotes typed with plain punctuation', () {
    final match = searcher
        .findQuote('"territory" - maps aren\'t', HighlightKind.reaction)
        .single;
    expect(textOf(match), '“territory” — maps aren’t');
  });

  test('marks a quote in every paragraph it touches', () {
    final match = searcher.findQuote(
      'maps aren’t.\n\nA Map',
      HighlightKind.reaction,
    );
    expect(match.map(textOf), ['maps aren’t.', 'A Map']);
  });

  test('finds what is in a footnote at its mark', () {
    final document = ContentParser.parse(
      '<p>One hare<span class="footnote-reference"><a href="#fnx">[1]</a></span>'
      ' ran. A hare sat.</p>'
      '<ol class="footnotes"><li id="fnx"><p>The hare, twice a hare.</p></li>'
      '</ol>',
    );
    final searcher = ContentSearcher(document);
    final matches = searcher.findAll('hare', HighlightKind.search);
    expect(matches.map((match) => match.single.start), [4, 8, 17]);
    expect(
      searcher.findAll('hare', HighlightKind.term),
      hasLength(2),
      reason: 'only a search looks there',
    );
  });

  test('finds nothing for nothing', () {
    expect(searcher.findAll(' ', HighlightKind.search), isEmpty);
    expect(searcher.findQuote('missing', HighlightKind.reaction), isEmpty);
  });
}
