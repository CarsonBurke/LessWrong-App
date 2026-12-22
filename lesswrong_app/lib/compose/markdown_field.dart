import 'dart:async';

import 'package:flutter/services.dart';
import 'package:lesswrong_app/compose/insert_image.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/content/widgets/content_block_view.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/sideways_scroll.dart';
import 'package:markdown/markdown.dart' as md;
import 'package:material_ui/material_ui.dart';

/// Buttons that insert markdown around the selection.
class MarkdownToolbar extends StatelessWidget {
  const MarkdownToolbar({
    required this.controller,
    required this.history,
    super.key,
  });

  final TextEditingController controller;

  /// What undoes changes to the text, those of the buttons included.
  final UndoHistoryController history;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    Widget button(IconData icon, String tooltip, VoidCallback onPressed) =>
        IconButton(
          icon: Icon(icon, size: 21),
          tooltip: tooltip,
          onPressed: onPressed,
        );
    return SidewaysScroll(
      child: Row(
        children: [
          ValueListenableBuilder(
            valueListenable: history,
            builder: (_, value, _) => Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.undo_rounded, size: 21),
                  tooltip: l10n.undo,
                  onPressed: value.canUndo ? history.undo : null,
                ),
                if (value.canRedo)
                  IconButton(
                    icon: const Icon(Icons.redo_rounded, size: 21),
                    tooltip: l10n.redo,
                    onPressed: history.redo,
                  ),
              ],
            ),
          ),
          button(
            Icons.format_bold_rounded,
            l10n.formatBold,
            () => controller.wrapSelection('**'),
          ),
          button(
            Icons.format_italic_rounded,
            l10n.formatItalic,
            () => controller.wrapSelection('*'),
          ),
          button(
            Icons.link_rounded,
            l10n.formatLink,
            controller.insertLink,
          ),
          button(
            Icons.image_outlined,
            l10n.formatImage,
            () => unawaited(insertImage(context, controller)),
          ),
          button(
            Icons.format_quote_rounded,
            l10n.quote,
            () => controller.prefixLines('> '),
          ),
          button(
            Icons.format_list_bulleted_rounded,
            l10n.formatList,
            () => controller.prefixLines('- '),
          ),
          button(
            Icons.format_list_numbered_rounded,
            l10n.formatNumberedList,
            () => controller.prefixLines('1. '),
          ),
          button(
            Icons.title_rounded,
            l10n.formatHeading,
            () => controller.prefixLines('## '),
          ),
          button(
            Icons.code_rounded,
            l10n.formatCode,
            () => controller.wrapSelection('`'),
          ),
          button(
            Icons.functions_rounded,
            l10n.formatMath,
            () => controller.wrapSelection(r'$'),
          ),
          button(
            Icons.visibility_off_outlined,
            l10n.formatSpoiler,
            () => controller.wrapSelection('\n:::spoiler\n', '\n:::\n'),
          ),
        ],
      ),
    );
  }
}

extension MarkdownEditing on TextEditingController {
  TextSelection get _range => selection.isValid
      ? selection
      : TextSelection.collapsed(offset: text.length);

  /// Puts [before] and [after] around the selection, or takes them away if
  /// they are already there.
  void wrapSelection(String before, [String? after]) {
    final close = after ?? before;
    final range = _range;
    final (start, end) = (range.start, range.end);
    final selected = text.substring(start, end);
    final isWrapped =
        start >= before.length &&
        text.startsWith(before, start - before.length) &&
        text.startsWith(close, end);
    if (isWrapped) {
      value = TextEditingValue(
        text: text.replaceRange(
          start - before.length,
          end + close.length,
          selected,
        ),
        selection: TextSelection(
          baseOffset: start - before.length,
          extentOffset: end - before.length,
        ),
      );
      return;
    }
    value = TextEditingValue(
      text: text.replaceRange(start, end, '$before$selected$close'),
      selection: TextSelection(
        baseOffset: start + before.length,
        extentOffset: end + before.length,
      ),
    );
  }

  /// Starts each selected line with [prefix], or stops doing so if they all
  /// do.
  void prefixLines(String prefix) {
    final range = _range;
    final start = range.start == 0
        ? 0
        : text.lastIndexOf('\n', range.start - 1) + 1;
    final lines = text.substring(start, range.end).split('\n');
    final isPrefixed = lines.every((line) => line.startsWith(prefix));
    final changed = lines
        .map(
          (line) => isPrefixed ? line.substring(prefix.length) : '$prefix$line',
        )
        .join('\n');
    value = TextEditingValue(
      text: text.replaceRange(start, range.end, changed),
      selection: TextSelection.collapsed(offset: start + changed.length),
    );
  }

  /// Makes the selection a link and leaves the cursor where the address goes.
  void insertLink() {
    final range = _range;
    final selected = text.substring(range.start, range.end);
    final isAddress = Uri.tryParse(selected)?.hasScheme ?? false;
    final link = isAddress ? '[]($selected)' : '[$selected]()';
    value = TextEditingValue(
      text: text.replaceRange(range.start, range.end, link),
      selection: TextSelection.collapsed(
        offset:
            range.start + (isAddress || selected.isEmpty ? 1 : link.length - 1),
      ),
    );
  }

  /// Puts an image where the cursor is, or after what is selected, on a line
  /// of its own.
  void insertImageAt(String address) {
    final at = _range.end;
    final before = text.substring(0, at);
    final after = text.substring(at);
    String gap(String breaks) => '\n' * (2 - breaks.length);
    final inserted = [
      if (before.isNotEmpty) gap(RegExp(r'\n{0,2}$').firstMatch(before)![0]!),
      '![]($address)',
      gap(RegExp(r'^\n{0,2}').firstMatch(after)![0]!),
    ].join();
    value = TextEditingValue(
      text: '$before$inserted$after',
      selection: TextSelection.collapsed(
        offset: before.length + inserted.length,
      ),
    );
  }

  /// Adds [quote] as a block quotation where the cursor is.
  void insertQuote(String quote) {
    final range = _range;
    final quoted = quote
        .split('\n')
        .map((line) => line.isEmpty ? '>' : '> $line')
        .join('\n');
    final before = text.substring(0, range.start);
    final gap = before.isEmpty || before.endsWith('\n\n') ? '' : '\n\n';
    final inserted = '$gap$quoted\n\n';
    value = TextEditingValue(
      text: text.replaceRange(range.start, range.end, inserted),
      selection: TextSelection.collapsed(
        offset: range.start + inserted.length,
      ),
    );
  }
}

/// Carries a list or quotation on to the next line, and ends it when Enter is
/// pressed on an empty item.
class MarkdownContinuation extends TextInputFormatter {
  const MarkdownContinuation();

  static final RegExp _marker = RegExp(
    r'^(\s*(?:> ?)*)(?:([-*+] )|(\d+)([.)] ))?',
  );

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final cursor = newValue.selection.baseOffset;
    final isEnter =
        oldValue.selection.isCollapsed &&
        newValue.selection.isCollapsed &&
        newValue.text.length == oldValue.text.length + 1 &&
        cursor == oldValue.selection.baseOffset + 1 &&
        newValue.text[cursor - 1] == '\n';
    if (!isEnter) return newValue;

    final text = oldValue.text;
    final end = cursor - 1;
    final start = end == 0 ? 0 : text.lastIndexOf('\n', end - 1) + 1;
    final line = text.substring(start, end);
    final match = _marker.firstMatch(line)!;
    final marker = match[0]!;
    if (marker.trim().isEmpty) return newValue;
    if (line.length == marker.length) {
      return TextEditingValue(
        text: text.replaceRange(start, end, ''),
        selection: TextSelection.collapsed(offset: start),
      );
    }
    final next = [
      match[1]!,
      ?match[2],
      if (match[3] case final number?) '${int.parse(number) + 1}${match[4]}',
    ].join();
    return TextEditingValue(
      text: newValue.text.replaceRange(cursor, cursor, next),
      selection: TextSelection.collapsed(offset: cursor + next.length),
    );
  }
}

/// Roughly what [markdown] will look like once posted. The site does its own
/// conversion, so exotic syntax can differ.
class MarkdownPreview extends StatelessWidget {
  const MarkdownPreview(this.markdown, {this.theme, super.key});

  final String markdown;
  final ContentTheme? theme;

  @override
  Widget build(BuildContext context) {
    final document = ContentParser.parse(markdownToSiteHtml(markdown));
    return SiteContentScope(
      document: document,
      theme: theme ?? ContentTheme.of(context).compact,
      child: ContentBlocks(document.blocks),
    );
  }
}

/// Converts markdown the way the site does, closely enough for a preview.
@visibleForTesting
String markdownToSiteHtml(String markdown) => md.markdownToHtml(
  markdown,
  extensionSet: md.ExtensionSet.gitHubWeb,
  blockSyntaxes: const [_SpoilerSyntax()],
  inlineSyntaxes: [_MathSyntax()],
);

/// `:::spoiler` to `:::`.
class _SpoilerSyntax extends md.BlockSyntax {
  const _SpoilerSyntax();

  @override
  RegExp get pattern => RegExp(r'^:::\s*spoiler\s*$');

  @override
  md.Node parse(md.BlockParser parser) {
    parser.advance();
    final lines = <md.Line>[];
    while (!parser.isDone && parser.current.content.trim() != ':::') {
      lines.add(parser.current);
      parser.advance();
    }
    if (!parser.isDone) parser.advance();
    return md.Element(
      'div',
      md.BlockParser(lines, parser.document).parseLines(),
    )..attributes['class'] = 'spoilers';
  }
}

/// `$x$` and `$$x$$`.
class _MathSyntax extends md.InlineSyntax {
  _MathSyntax() : super(r'(\${1,2})(?!\s)([^$\n]+?)(?<!\s)\1');

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    final isDisplay = match[1] == r'$$';
    parser.addNode(
      md.Element.text(
        'span',
        isDisplay ? '\\[${match[2]}\\]' : '\\(${match[2]}\\)',
      )..attributes['class'] = 'math-tex',
    );
    return true;
  }
}
