import 'package:flutter/widgets.dart';

/// Spans in which no line breaks between a widget and the word it touches: a
/// footnote mark stays with its word, and a formula with the brackets and
/// commas around it.
///
/// Flutter allows a break on either side of any widget in text, whatever is
/// next to it. The only way to forbid that is to make one widget of them all.
class GluedSpans {
  /// The [pieces] are in a paragraph of the given [style]. Lines may also end
  /// at [breaks], positions between two widgets.
  factory GluedSpans(
    List<InlineSpan> pieces, {
    required TextStyle style,
    Set<int> breaks = const {},
  }) {
    final text = StringBuffer();
    final starts = <int>[];
    final widgets = <int>[];
    for (final piece in pieces) {
      starts.add(text.length);
      if (piece is TextSpan) {
        text.write(piece.text);
      } else {
        widgets.add(text.length);
        text.write(_widget);
      }
    }
    final groups = _groups(text.toString(), widgets, breaks);
    if (groups.isEmpty) return GluedSpans._(pieces, const []);

    final spans = <InlineSpan>[];
    var group = 0;
    var glued = <InlineSpan>[];
    for (final (index, piece) in pieces.indexed) {
      final start = starts[index];
      final end = start + (piece is TextSpan ? piece.text!.length : 1);
      var from = start;
      while (from < end) {
        while (group < groups.length && groups[group].end <= from) {
          group++;
        }
        final next = group < groups.length ? groups[group] : null;
        final isGlued = next != null && next.start <= from;
        final to = switch (next) {
          null => end,
          _ => (isGlued ? next.end : next.start).clamp(from, end),
        };
        final part = piece is TextSpan && (from > start || to < end)
            ? TextSpan(
                text: piece.text!.substring(from - start, to - start),
                style: piece.style,
                recognizer: piece.recognizer,
              )
            : piece;
        if (!isGlued) {
          spans.add(part);
        } else {
          glued.add(part);
          if (to == next.end) {
            spans.add(_unit(glued, style));
            glued = [];
          }
        }
        from = to;
      }
    }
    return GluedSpans._(spans, groups);
  }

  GluedSpans._(this.spans, this._ranges);

  final List<InlineSpan> spans;
  final List<TextRange> _ranges;

  static const _widget = '\uFFFC';
  static final _space = RegExp(r'\s');

  /// The position in [spans] of the character that was at [offset].
  int positionOf(int offset) {
    var position = offset;
    for (final group in _ranges) {
      if (group.start >= offset) break;
      // A group takes up a single position.
      final covered = offset < group.end ? offset : group.end - 1;
      position -= covered - group.start;
    }
    return position;
  }

  static List<TextRange> _groups(
    String text,
    List<int> widgets,
    Set<int> breaks,
  ) {
    final groups = <TextRange>[];
    for (final widget in widgets) {
      var start = widget;
      while (start > 0 && !breaks.contains(start) && _isGlue(text[start - 1])) {
        if (start < widget && _isDash(text[start - 1])) break;
        start--;
      }
      var end = widget + 1;
      while (end < text.length && !breaks.contains(end) && _isGlue(text[end])) {
        end++;
        if (_isDash(text[end - 1])) break;
      }
      if (end - start == 1) continue;
      final last = groups.lastOrNull;
      if (last != null && start < last.end) {
        groups.last = TextRange(start: last.start, end: end);
      } else {
        groups.add(TextRange(start: start, end: end));
      }
    }
    return groups;
  }

  /// Some scripts are written without spaces, and break anywhere.
  static bool _isGlue(String character) =>
      character == _widget ||
      !_space.hasMatch(character) && character.codeUnitAt(0) < 0x2e80;

  static bool _isDash(String character) =>
      character == '\u2013' || character == '\u2014';

  static InlineSpan _unit(List<InlineSpan> children, TextStyle style) =>
      WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        // The paragraph around it already applies the system's text scale.
        child: MediaQuery.withNoTextScaling(
          child: Text.rich(TextSpan(style: style, children: children)),
        ),
      );
}
