import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/content/model/content_document.dart';

enum HighlightKind {
  /// A search match, or the one currently in focus.
  search,
  activeSearch,

  /// The passage being read aloud.
  speech,

  /// A passage somebody reacted to.
  reaction,

  /// A word the post's glossary explains.
  term,
}

/// A marked range of characters within one [TextFlow].
class ContentHighlight extends Equatable {
  const ContentHighlight({
    required this.flow,
    required this.start,
    required this.end,
    required this.kind,
    this.data,
  });

  /// [TextFlow.index].
  final int flow;
  final int start;
  final int end;
  final HighlightKind kind;

  /// What was matched: the quoted text for a reaction, the term for a glossary
  /// entry.
  final String? data;

  @override
  List<Object?> get props => [flow, start, end, kind, data];
}

/// Finds text within a document.
///
/// Quotes come from a browser selection, so they can span paragraphs and
/// differ from the document in white space and typography. Matching therefore
/// runs on a normalised copy of the whole text, with a map back to the
/// original positions.
class ContentSearcher {
  ContentSearcher(this._document) {
    for (final entry in _document.flows) {
      final flow = entry.flow;
      final text = flow.plainText;
      for (var offset = 0; offset < text.length; offset++) {
        final normalised = _normalise(text.codeUnitAt(offset));
        if (normalised == null) continue;
        _buffer.writeCharCode(normalised);
        _positions.add((flow: flow.index, offset: offset));
      }
    }
    _haystack = _buffer.toString();
  }

  final ContentDocument _document;
  final StringBuffer _buffer = StringBuffer();
  final List<({int flow, int offset})> _positions = [];
  late final String _haystack;

  /// The first occurrence of [quote], as one highlight per paragraph touched.
  List<ContentHighlight> findQuote(String quote, HighlightKind kind) {
    final needle = _normaliseAll(quote);
    if (needle.isEmpty) return const [];
    final start = _haystack.indexOf(needle);
    if (start < 0) return const [];
    return _highlights(start, start + needle.length, kind, quote);
  }

  /// Every occurrence of [query], each as a group of highlights.
  ///
  /// A search also covers footnotes. Those are not on the page, so what it
  /// finds there is highlighted at the mark that opens the note.
  List<List<ContentHighlight>> findAll(
    String query,
    HighlightKind kind, {
    bool wholeWords = false,
    int limit = 1000,
  }) {
    final needle = _normaliseAll(query);
    if (needle.isEmpty) return const [];
    final matches = <List<ContentHighlight>>[];
    var from = 0;
    while (matches.length < limit) {
      final start = _haystack.indexOf(needle, from);
      if (start < 0) break;
      final end = start + needle.length;
      from = end;
      if (wholeWords && !(_isBoundary(start) && _isBoundary(end))) continue;
      matches.add(_highlights(start, end, kind, query));
    }
    if (kind != HighlightKind.search) return matches;
    return [...matches, ..._findInFootnotes(needle, query)]..sort((a, b) {
      final order = a.first.flow.compareTo(b.first.flow);
      return order != 0 ? order : a.first.start.compareTo(b.first.start);
    });
  }

  Iterable<List<ContentHighlight>> _findInFootnotes(
    String needle,
    String query,
  ) sync* {
    if (_document.footnotes.isEmpty) return;
    final containing = {
      for (final MapEntry(:key, :value) in _document.footnotes.entries)
        if (_normaliseAll(
          value.children
              .expand(flowsIn)
              .map((flow) => flow.plainText)
              .join('\n'),
        ).contains(needle))
          key,
    };
    for (final (:flow, block: _) in _document.flows) {
      var offset = 0;
      for (final run in flow.runs) {
        // A note can be referred to more than once.
        if (run is FootnoteRun && containing.remove(run.id)) {
          yield [
            ContentHighlight(
              flow: flow.index,
              start: offset,
              end: offset + 1,
              kind: HighlightKind.search,
              data: query,
            ),
          ];
        }
        offset += run.plainText.length;
      }
    }
  }

  /// Whether a word starts or ends at [index]. White space is gone from the
  /// normalised text, so this looks at the original.
  bool _isBoundary(int index) {
    if (index == 0 || index == _positions.length) return true;
    final before = _positions[index - 1];
    final after = _positions[index];
    if (before.flow != after.flow || after.offset != before.offset + 1) {
      return true;
    }
    return !_isLetterOrDigit(_haystack.codeUnitAt(index - 1)) ||
        !_isLetterOrDigit(_haystack.codeUnitAt(index));
  }

  List<ContentHighlight> _highlights(
    int start,
    int end,
    HighlightKind kind,
    String data,
  ) {
    final highlights = <ContentHighlight>[];
    var from = start;
    for (var index = start; index < end; index++) {
      final isLast =
          index == end - 1 ||
          _positions[index + 1].flow != _positions[index].flow;
      if (!isLast) continue;
      highlights.add(
        ContentHighlight(
          flow: _positions[index].flow,
          start: _positions[from].offset,
          end: _positions[index].offset + 1,
          kind: kind,
          data: data,
        ),
      );
      from = index + 1;
    }
    return highlights;
  }

  static bool _isLetterOrDigit(int unit) =>
      (unit >= 0x30 && unit <= 0x39) ||
      (unit >= 0x61 && unit <= 0x7a) ||
      unit > 0xbf;

  static String _normaliseAll(String text) => String.fromCharCodes([
    for (final unit in text.codeUnits) ?_normalise(unit),
  ]);

  /// Folds case and typographic variants, and drops white space. `null` means
  /// the character is ignored.
  static int? _normalise(int unit) => switch (unit) {
    0x20 || 0x09 || 0x0a || 0x0d || 0xa0 || 0xfffc || 0x200b => null,
    0x2018 || 0x2019 => 0x27,
    0x201c || 0x201d => 0x22,
    0x2010 || 0x2011 || 0x2012 || 0x2013 || 0x2014 => 0x2d,
    >= 0x41 && <= 0x5a => unit + 0x20,
    _ => unit,
  };
}
