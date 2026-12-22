import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/compose/markdown_field.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/content/model/content_document.dart';

/// Writes and reads selections as text: `|` is a cursor, `[...]` a range.
TextEditingValue _value(String marked) {
  if (marked.contains('|')) {
    return TextEditingValue(
      text: marked.replaceFirst('|', ''),
      selection: TextSelection.collapsed(offset: marked.indexOf('|')),
    );
  }
  final start = marked.indexOf('«');
  return TextEditingValue(
    text: marked.replaceAll(RegExp('[«»]'), ''),
    selection: TextSelection(
      baseOffset: start,
      extentOffset: marked.indexOf('»') - 1,
    ),
  );
}

String _marked(TextEditingValue value) {
  final TextEditingValue(:text, :selection) = value;
  return selection.isCollapsed
      ? text.replaceRange(selection.start, selection.start, '|')
      : '${selection.textBefore(text)}«${selection.textInside(text)}»'
            '${selection.textAfter(text)}';
}

void main() {
  test('an image goes on a line of its own', () {
    for (final (before, after, expected) in [
      ('', '', '![](a)\n\n'),
      ('Text', '', 'Text\n\n![](a)\n\n'),
      ('Text\n', 'More', 'Text\n\n![](a)\n\nMore'),
      ('Text\n\n', '\n\nMore', 'Text\n\n![](a)\n\nMore'),
    ]) {
      final controller = TextEditingController(text: '$before$after')
        ..selection = TextSelection.collapsed(offset: before.length)
        ..insertImageAt('a');
      expect(controller.text, expected);
      expect(controller.selection.isValid, isTrue);
      controller.dispose();
    }
  });

  String edit(String from, void Function(TextEditingController) change) {
    final controller = TextEditingController.fromValue(_value(from));
    addTearDown(controller.dispose);
    change(controller);
    return _marked(controller.value);
  }

  test('an image leaves the selected text alone', () {
    expect(
      edit('a «b» c', (it) => it.insertImageAt('x')),
      'a b\n\n![](x)\n\n| c',
    );
  });

  test('emphasis goes on and comes off', () {
    void bold(TextEditingController it) => it.wrapSelection('**');
    expect(edit('a «b» c', bold), 'a **«b»** c');
    expect(edit('a **«b»** c', bold), 'a «b» c');
    expect(edit('a |', bold), 'a **|**');
  });

  test('lines are prefixed together', () {
    void list(TextEditingController it) => it.prefixLines('- ');
    expect(edit('x\na«b\nc»d', list), 'x\n- ab\n- c|d');
    expect(edit('- a|', list), 'a|');
    expect(edit('|', list), '- |');
  });

  test('links leave the cursor where something is missing', () {
    void link(TextEditingController it) => it.insertLink();
    expect(edit('«text»', link), '[text](|)');
    expect(edit('«https://a.b/»', link), '[|](https://a.b/)');
    expect(edit('|', link), '[|]()');
  });

  test('quotes stand in paragraphs of their own', () {
    expect(
      edit('Yes|', (it) => it.insertQuote('a\n\nb')),
      'Yes\n\n> a\n>\n> b\n\n|',
    );
  });

  group('Enter', () {
    String enter(String from) {
      final before = _value(from);
      final cursor = before.selection.start;
      return _marked(
        const MarkdownContinuation().formatEditUpdate(
          before,
          TextEditingValue(
            text: before.text.replaceRange(cursor, cursor, '\n'),
            selection: TextSelection.collapsed(offset: cursor + 1),
          ),
        ),
      );
    }

    test('continues lists and quotations', () {
      expect(enter('- a|'), '- a\n- |');
      expect(enter('  9. a|b'), '  9. a\n  10. |b');
      expect(enter('> - a|'), '> - a\n> - |');
      expect(enter('plain|'), 'plain\n|');
    });

    test('ends them on an empty item', () {
      expect(enter('- a\n- |'), '- a\n|');
      expect(enter('> |\nb'), '|\nb');
    });
  });

  test('the preview understands the site’s own syntax', () {
    final blocks = ContentParser.parse(
      markdownToSiteHtml(
        'So \$x^2\$ costs \$5 or \$6.\n\n\$\$y\$\$\n\n'
        ':::spoiler\nIt *was* the butler.\n:::\n\nEnd',
      ),
    ).blocks;
    final first = (blocks[0] as ParagraphBlock).flow;
    expect((first.runs[1] as MathRun).tex, 'x^2');
    expect(first.plainText, contains(r'$5 or $6'));
    expect((blocks[1] as MathBlock).tex, 'y');
    expect(blocks[2], isA<SpoilerBlock>());
    expect(blocks[3], isA<ParagraphBlock>());
  });
}
