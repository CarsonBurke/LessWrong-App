import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:lesswrong_app/content/content_highlight.dart';
import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/content/widgets/content_image.dart';
import 'package:lesswrong_app/content/widgets/content_scope.dart';
import 'package:lesswrong_app/content/widgets/footnote_sheet.dart';
import 'package:lesswrong_app/content/widgets/glued_spans.dart';
import 'package:lesswrong_app/content/widgets/intrinsic_width_hint.dart';
import 'package:lesswrong_app/content/widgets/link_recognizer.dart';
import 'package:lesswrong_app/content/widgets/margin_lines.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Lays out one [TextFlow]: styled text, links, mathematics, footnote marks
/// and highlights.
class FlowText extends StatefulWidget {
  const FlowText(
    this.flow, {
    this.style,
    this.align = ContentAlign.start,
    this.maxLines,
    super.key,
  });

  final TextFlow flow;

  /// Overrides the scope's body style.
  final TextStyle? style;
  final ContentAlign align;
  final int? maxLines;

  @override
  State<FlowText> createState() => _FlowTextState();
}

class _FlowTextState extends State<FlowText> {
  final List<GestureRecognizerDisposer> _recognizers = [];
  InlineSpan? _span;

  /// Passages with reactions, as positions in [_span].
  List<TextRange> _reactions = const [];
  late ContentScope _scope;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scope = ContentScope.of(context);
    _span = null;
  }

  @override
  void didUpdateWidget(FlowText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.flow != widget.flow || oldWidget.style != widget.style) {
      _span = null;
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  void _disposeRecognizers() {
    for (final dispose in _recognizers) {
      dispose();
    }
    _recognizers.clear();
  }

  TextStyle get _baseStyle => widget.style ?? _scope.theme.body;

  @override
  Widget build(BuildContext context) {
    final isJustified =
        _scope.theme.isJustified &&
        widget.style == null &&
        widget.align == ContentAlign.start;
    final text = Text.rich(
      _span ??= _build(),
      maxLines: widget.maxLines,
      overflow: widget.maxLines == null ? null : TextOverflow.ellipsis,
      textAlign: switch (widget.align) {
        ContentAlign.center => TextAlign.center,
        ContentAlign.end => TextAlign.end,
        ContentAlign.start => isJustified ? TextAlign.justify : TextAlign.start,
      },
    );
    final paragraph = SelectionContainer.maybeOf(context) == null
        ? text
        : _SelectableParagraph(child: text);
    return _reactions.isEmpty
        ? paragraph
        : MarginLines(
            passages: _reactions,
            color: _scope.theme.palette.accent.withValues(alpha: 0.45),
            child: paragraph,
          );
  }

  InlineSpan _build() {
    _disposeRecognizers();
    final highlights = _scope.highlightsFor(widget.flow);
    final spans = <InlineSpan>[];
    // Where each run starts, in the flow and among the spans.
    final starts = <({int offset, int position})>[];
    // Where a line may end within a formula.
    final breaks = <int>{};
    var offset = 0;
    var position = 0;
    for (final run in widget.flow.runs) {
      starts.add((offset: offset, position: position));
      final first = spans.length;
      final length = run.plainText.length;
      switch (run) {
        case TextRun(isShifted: false):
          _addText(run, offset, highlights, spans);
        case final TextRun shifted:
          spans.add(_shifted(shifted));
        case final MathRun math:
          final parts = _math(math);
          spans.addAll(parts);
          breaks.addAll([
            for (var part = 1; part < parts.length; part++) position + part,
          ]);
        case final FootnoteRun footnote:
          spans.add(
            _footnote(
              footnote,
              highlights
                  .where(
                    (it) =>
                        it.kind != HighlightKind.reaction &&
                        it.start <= offset &&
                        it.end > offset,
                  )
                  // What was searched for comes after what is only marked.
                  .lastOrNull,
            ),
          );
        case final ImageRun image:
          spans.add(_image(image));
      }
      offset += length;
      for (final span in spans.skip(first)) {
        position += span is TextSpan ? span.text!.length : 1;
      }
    }

    final glued = GluedSpans(spans, style: _baseStyle, breaks: breaks);
    int positionOf(int offset) {
      final start = starts.lastWhere((start) => start.offset <= offset);
      return glued.positionOf(start.position + offset - start.offset);
    }

    _reactions = [
      for (final highlight in highlights)
        if (highlight.kind == HighlightKind.reaction)
          TextRange(
            start: positionOf(highlight.start),
            end: positionOf(highlight.end - 1) + 1,
          ),
    ];
    return TextSpan(style: _baseStyle, children: glued.spans);
  }

  /// Splits [run] wherever a highlight starts or ends inside it.
  void _addText(
    TextRun run,
    int offset,
    List<ContentHighlight> highlights,
    List<InlineSpan> spans,
  ) {
    final style = _styleOf(run);
    final recognizer = run.href == null ? null : _linkRecognizer(run.href!);
    final end = offset + run.text.length;
    final active = [
      for (final highlight in highlights)
        if (highlight.start < end && highlight.end > offset) highlight,
    ];
    if (active.isEmpty) {
      spans.add(
        TextSpan(text: run.text, style: style, recognizer: recognizer),
      );
      return;
    }

    final cuts = {
      offset,
      end,
      for (final highlight in active) ...[
        math.max(offset, highlight.start),
        math.min(end, highlight.end),
      ],
    }.toList()..sort();
    for (var index = 0; index < cuts.length - 1; index++) {
      final (from, to) = (cuts[index], cuts[index + 1]);
      final covering = active.where(
        (highlight) => highlight.start <= from && highlight.end >= to,
      );
      final tappable = covering
          .where(
            (highlight) =>
                highlight.kind == HighlightKind.reaction ||
                highlight.kind == HighlightKind.term,
          )
          .firstOrNull;
      spans.add(
        TextSpan(
          text: run.text.substring(from - offset, to - offset),
          style: covering.fold<TextStyle>(
            style ?? const TextStyle(),
            _highlighted,
          ),
          recognizer:
              recognizer ??
              (tappable == null ? null : _highlightRecognizer(tappable)),
        ),
      );
    }
  }

  TextStyle _highlighted(TextStyle style, ContentHighlight highlight) {
    final palette = _scope.theme.palette;
    return switch (highlight.kind) {
      HighlightKind.search || HighlightKind.speech => style.copyWith(
        backgroundColor: palette.warm,
      ),
      HighlightKind.activeSearch => style.copyWith(
        backgroundColor: palette.accent,
        color: palette.onAccent,
      ),
      // Marked in the margin: whole paragraphs get reactions, and underlining
      // them would make them hard to read.
      HighlightKind.reaction => style,
      HighlightKind.term => style.copyWith(
        decoration: TextDecoration.underline,
        decorationColor: palette.faint,
        decorationStyle: TextDecorationStyle.dotted,
      ),
    };
  }

  TextStyle? _styleOf(TextRun run) {
    final marks = run.marks;
    if (marks == TextMarks.none && run.href == null) return null;
    final theme = _scope.theme;
    var style = const TextStyle();
    if (marks.has(TextMarks.code)) {
      style = theme.code.copyWith(
        height: _baseStyle.height,
        fontSize: _baseStyle.fontSize! * 0.84,
        backgroundColor: theme.palette.surfaceHigh,
      );
    }
    if (marks.has(TextMarks.bold)) {
      style = style.copyWith(
        fontWeight: FontWeight.w700,
        fontVariations: const [FontVariation.weight(700)],
      );
    }
    if (marks.has(TextMarks.italic)) {
      style = style.copyWith(fontStyle: FontStyle.italic);
    }
    final decorations = [
      if (marks.has(TextMarks.underline)) TextDecoration.underline,
      if (marks.has(TextMarks.strike)) TextDecoration.lineThrough,
    ];
    if (decorations.isNotEmpty) {
      style = style.copyWith(decoration: TextDecoration.combine(decorations));
    }
    if (run.href != null) style = style.copyWith(color: theme.link);
    return style;
  }

  InlineSpan _shifted(TextRun run) {
    final isRaised = run.marks.has(TextMarks.superscript);
    final style = _baseStyle.merge(_styleOf(run));
    final size = style.fontSize!;
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: Transform.translate(
        offset: Offset(0, size * (isRaised ? -0.35 : 0.15)),
        child: _tappable(
          run.href,
          // The enclosing paragraph already applies the system's text scale.
          MediaQuery.withNoTextScaling(
            child: Text(
              run.text,
              style: style.copyWith(fontSize: size * 0.72, height: 1),
            ),
          ),
        ),
      ),
    );
  }

  /// Long formulas may wrap, but only where TeX itself would allow it.
  List<InlineSpan> _math(MathRun run) {
    if (run.tex.isEmpty) {
      return [
        TextSpan(
          text: '[${context.l10n.mathMissing}]',
          style: TextStyle(color: _scope.theme.palette.muted),
        ),
      ];
    }
    final widget = Math.tex(
      run.tex,
      mathStyle: MathStyle.text,
      textStyle: _baseStyle.copyWith(
        color: run.href == null ? null : _scope.theme.link,
        height: 1,
      ),
      textScaleFactor: 1,
      onErrorFallback: (_) => Text(run.tex, style: _scope.theme.code),
    );
    final parts = run.tex.length < 24 ? [widget] : widget.texBreak().parts;
    return [
      for (final part in parts)
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: DryBaselineHint(child: _tappable(run.href, part)),
        ),
    ];
  }

  /// A [highlight] on the mark means that the note holds what was looked for.
  InlineSpan _footnote(FootnoteRun run, ContentHighlight? highlight) {
    final size = _baseStyle.fontSize!;
    final style = _baseStyle.copyWith(
      color: _scope.theme.link,
      fontSize: size * 0.72,
      fontWeight: FontWeight.w600,
      height: 1,
    );
    return WidgetSpan(
      alignment: PlaceholderAlignment.baseline,
      baseline: TextBaseline.alphabetic,
      child: Transform.translate(
        offset: Offset(0, -size * 0.32),
        child: Semantics(
          button: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => showFootnote(context, _scope, run),
            child: Padding(
              // Widens the target without moving the text far apart.
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xxs,
              ),
              child: MediaQuery.withNoTextScaling(
                child: Text(
                  run.label,
                  style: highlight == null
                      ? style
                      : _highlighted(style, highlight),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  InlineSpan _image(ImageRun run) => WidgetSpan(
    alignment: PlaceholderAlignment.middle,
    child: _tappable(
      run.href,
      ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: run.height ?? _baseStyle.fontSize! * 8,
        ),
        child: ContentNetworkImage(url: run.url, semanticLabel: run.alt),
      ),
    ),
  );

  Widget _tappable(String? href, Widget child) => href == null
      ? child
      : Semantics(
          link: true,
          child: GestureDetector(
            onTap: () => openContentLink(_scope, href),
            onLongPress: () => _scope.onLinkLongPress?.call(href),
            child: child,
          ),
        );

  LinkRecognizer _linkRecognizer(String href) {
    final recognizer = LinkRecognizer(
      onTap: () => openContentLink(_scope, href),
      onLongPress: _scope.onLinkLongPress == null || href.startsWith('#')
          ? null
          : () => _scope.onLinkLongPress?.call(href),
    );
    _recognizers.add(recognizer.dispose);
    return recognizer;
  }

  LinkRecognizer _highlightRecognizer(ContentHighlight highlight) {
    final recognizer = LinkRecognizer(
      onTap: () => _scope.onHighlightTap?.call(highlight),
    );
    _recognizers.add(recognizer.dispose);
    return recognizer;
  }
}

/// Ends a paragraph's part of a selection with a blank line, without which the
/// last word of one paragraph would run into the first of the next.
class _SelectableParagraph extends StatefulWidget {
  const _SelectableParagraph({required this.child});

  final Widget child;

  @override
  State<_SelectableParagraph> createState() => _SelectableParagraphState();
}

class _SelectableParagraphState extends State<_SelectableParagraph> {
  final _delegate = _ParagraphSelectionDelegate();

  @override
  void dispose() {
    _delegate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      SelectionContainer(delegate: _delegate, child: widget.child);
}

class _ParagraphSelectionDelegate extends StaticSelectionContainerDelegate {
  @override
  SelectedContent? getSelectedContent() {
    final content = super.getSelectedContent();
    final range = getSelection();
    if (content == null || range == null) return content;
    final isToTheEnd =
        math.max(range.startOffset, range.endOffset) >= contentLength;
    return isToTheEnd
        ? SelectedContent(plainText: '${content.plainText}\n\n')
        : content;
  }
}

typedef GestureRecognizerDisposer = void Function();

/// Follows [href], staying on the page when it points within [scope].
void openContentLink(ContentScope scope, String href) {
  if (href.startsWith('#')) {
    final block = scope.document.blockAt(href.substring(1));
    if (block != null) scope.onAnchorTap?.call(block);
    return;
  }
  scope.onLinkTap?.call(href);
}
