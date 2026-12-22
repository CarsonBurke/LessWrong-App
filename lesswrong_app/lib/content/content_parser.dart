import 'dart:collection';
import 'dart:convert';
import 'dart:isolate';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:lesswrong_app/api/api_config.dart';
import 'package:lesswrong_app/content/model/content_document.dart';

/// Turns LessWrong's HTML into a [ContentDocument].
///
/// The site has accumulated the output of several editors since 2009, so this
/// recognises each one's way of writing footnotes, mathematics, spoilers and
/// so on, and maps them to a single vocabulary. Unknown elements are never
/// dropped: their contents are kept as ordinary text.
abstract final class ContentParser {
  /// Beyond this many characters, parsing takes longer than a frame.
  static const int _isolateThreshold = 24 * 1024;

  static ContentDocument parse(String source) => _Parser().parse(source);

  /// Parses off the UI thread when the source is large.
  static Future<ContentDocument> parseAsync(String source) async =>
      source.length < _isolateThreshold
      ? parse(source)
      : Isolate.run(() => parse(source));
}

/// Parses small documents once each.
///
/// Comments are parsed as they scroll into view. Scrolling back should not
/// parse them again.
class ContentCache {
  static const _capacity = 400;

  final Map<String, ContentDocument> _entries = {};

  ContentDocument parse(String source) {
    // Removing and re-inserting keeps the map in order of last use.
    final document = _entries.remove(source) ?? ContentParser.parse(source);
    _entries[source] = document;
    if (_entries.length > _capacity) _entries.remove(_entries.keys.first);
    return document;
  }
}

const _blockElements = {
  'address', 'article', 'aside', 'blockquote', 'body', 'center', 'dd', //
  'details', 'div', 'dl', 'dt', 'figure', 'footer', 'h1', 'h2', 'h3', 'h4',
  'h5', 'h6', 'header', 'hr', 'iframe', 'li', 'main', 'nav', 'ol', 'p', 'pre',
  'section', 'table', 'ul', 'video', 'audio', 'ck-cta-button',
};

const _ignoredElements = {'style', 'script', 'head', 'template', 'noscript'};

class _Parser {
  final Map<String, Footnote> _footnotes = {};
  final List<TextFlow> _flows = [];

  /// Set while parsing footnotes, whose text is not part of the main flow.
  bool _isInFootnote = false;

  ContentDocument parse(String source) {
    if (source.trim().isEmpty) return ContentDocument.empty;
    final body = html.parse(source).body;
    if (body == null) return ContentDocument.empty;

    final blocks = <ContentBlock>[];
    final headings = <ContentHeading>[];
    final anchors = <String, int>{};
    final flowBlocks = <int>[];
    final usedAnchors = <String>{};

    for (final node in _topLevelNodes(body)) {
      final index = blocks.length;
      if (node is dom.Element) {
        for (final id in _idsWithin(node)) {
          anchors.putIfAbsent(id, () => index);
        }
      }
      final parsed = _parseBlocks([node]);
      for (final block in parsed) {
        final heading = _headingFor(block, blocks.length);
        if (heading != null) {
          headings.add(heading);
          final title = parsed.length == 1 ? node.text : null;
          anchors.putIfAbsent(
            _anchorFor(title ?? heading.title, usedAnchors),
            () => blocks.length,
          );
        }
        blocks.add(block);
      }
      // Every flow created since the last node belongs to the blocks it made.
      while (flowBlocks.length < _flows.length) {
        flowBlocks.add(
          _blockContaining(_flows[flowBlocks.length], blocks, from: index),
        );
      }
    }

    return ContentDocument(
      blocks: blocks,
      footnotes: _footnotes,
      headings: _normaliseLevels(headings),
      // A post can end with an anchor that has no content after it.
      anchors: {
        for (final MapEntry(:key, :value) in anchors.entries)
          if (blocks.isNotEmpty)
            key: value < blocks.length ? value : blocks.length - 1,
      },
      flows: [
        for (final (index, flow) in _flows.indexed)
          (flow: flow, block: flowBlocks[index]),
      ],
    );
  }

  // ------------------------------------------------------------- structure

  /// Unwraps containers, so that a post wrapped in a single `div` still
  /// becomes many lazily built blocks. Runs of loose text are regrouped into
  /// one node each.
  Iterable<dom.Node> _topLevelNodes(dom.Element parent) sync* {
    var loose = <dom.Node>[];
    dom.Element wrapLoose() {
      final wrapper = dom.Element.tag('p');
      // Appending moves a node out of its parent, so work on copies.
      loose.map((node) => node.clone(true)).forEach(wrapper.append);
      loose = [];
      return wrapper;
    }

    for (final node in parent.nodes) {
      if (!_isBlock(node)) {
        if (node is dom.Text && node.text.trim().isEmpty && loose.isEmpty) {
          continue;
        }
        loose.add(node);
        continue;
      }
      if (loose.isNotEmpty) yield wrapLoose();
      final element = node as dom.Element;
      if (_isPlainContainer(element)) {
        yield* _topLevelNodes(element);
      } else {
        yield element;
      }
    }
    if (loose.isNotEmpty) yield wrapLoose();
  }

  bool _isPlainContainer(dom.Element element) =>
      const {'div', 'article', 'main', 'section', 'center', 'body'}.contains(
        element.localName,
      ) &&
      _specialBlock(element) == null &&
      !_isFootnoteSection(element) &&
      element.id.isEmpty;

  bool _isBlock(dom.Node node) {
    if (node is! dom.Element) return false;
    if (_blockElements.contains(node.localName)) return true;
    if (node.classes.contains('ck-cta-button')) return true;
    // Older posts nest block elements inside spans and links.
    return const {'span', 'a', 'font', 'b', 'i', 'em', 'strong'}.contains(
          node.localName,
        ) &&
        !_isMath(node) &&
        node.children.any(_isBlock);
  }

  List<ContentBlock> _parseBlocks(
    Iterable<dom.Node> nodes, {
    ContentAlign align = ContentAlign.start,
    TextMarks marks = TextMarks.none,
    String? href,
  }) {
    final blocks = <ContentBlock>[];
    var inline = _InlineBuilder();

    void flush() {
      final pieces = inline.finish();
      inline = _InlineBuilder();
      blocks.addAll(_paragraphs(pieces, align));
    }

    for (final node in nodes) {
      if (_isBlock(node)) {
        flush();
        blocks.addAll(
          _parseBlock(
            node as dom.Element,
            align: align,
            marks: marks,
            href: href,
          ),
        );
      } else {
        _collectInline(node, inline, marks, href);
      }
    }
    flush();
    return _mergeSpoilers(blocks);
  }

  List<ContentBlock> _parseBlock(
    dom.Element element, {
    required ContentAlign align,
    required TextMarks marks,
    required String? href,
  }) {
    if (element.classes.contains('footnotes-sep')) return const [];
    // Notes that are not marked up as such stay where they are.
    if (_isFootnoteSection(element) && _readFootnotes(element)) return const [];
    final special = _specialBlock(element);
    if (special != null) return special();

    final alignment = _alignOf(element) ?? align;
    List<ContentBlock> children({TextMarks extra = TextMarks.none}) =>
        _parseBlocks(
          element.nodes,
          align: alignment,
          marks: marks | extra,
          href: href,
        );

    switch (element.localName) {
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        final level = int.parse(element.localName!.substring(1));
        return [
          for (final block in children())
            if (block is ParagraphBlock)
              HeadingBlock(level, block.flow)
            else
              block,
        ];
      case 'ul' || 'ol':
        return [_parseList(element)];
      case 'li':
        // A list item without a list.
        return [
          ListBlock([children()]),
        ];
      case 'blockquote':
        final quoted = children();
        return quoted.isEmpty ? const [] : [QuoteBlock(quoted)];
      case 'pre':
        final code = _codeText(element);
        return code.trim().isEmpty ? const [] : [CodeBlock(code)];
      case 'hr':
        return const [DividerBlock()];
      case 'figure':
        return _parseFigure(element);
      case 'table':
        final table = _parseTable(element);
        return table == null ? const [] : [table];
      case 'details':
        return [_parseDetails(element)];
      case 'iframe' || 'video' || 'audio':
        final url =
            _attribute(element, 'src') ??
            _attribute(element.querySelector('source'), 'src');
        return url == null
            ? const []
            : [
                EmbedBlock(
                  ApiConfig.mediaUrl(url),
                  title: element.attributes['title'] ?? '',
                ),
              ];
      case 'dt':
        return children(extra: TextMarks.bold);
      case 'span' || 'a' || 'font' || 'b' || 'i' || 'em' || 'strong':
        return _parseBlocks(
          element.nodes,
          align: alignment,
          marks: marks | _marksOf(element),
          href: element.localName == 'a' ? element.attributes['href'] : href,
        );
      default:
        return children();
    }
  }

  /// Recognises blocks identified by class or attribute rather than tag.
  List<ContentBlock> Function()? _specialBlock(dom.Element element) {
    final classes = element.classes;
    if (classes.contains('spoilers') ||
        classes.contains('spoiler') ||
        classes.contains('spoiler-v2')) {
      return () {
        final hidden = _parseBlocks(element.nodes);
        return hidden.isEmpty ? const [] : [SpoilerBlock(hidden)];
      };
    }
    if (classes.contains('detailsBlock')) {
      return () => [_parseDetails(element)];
    }
    if (classes.contains('llm-content-block')) {
      return () => [
        ModelTextBlock(
          _parseBlocks(
            element.nodes.where(
              (node) =>
                  node is! dom.Element ||
                  !node.classes.contains('llm-content-block-header'),
            ),
          ),
          model: element.attributes['data-model-name'] ?? '',
        ),
      ];
    }
    if (classes.contains('dialogue-message')) {
      return () {
        final header = element.querySelector('.dialogue-message-header');
        final speaker =
            header?.text.trim() ?? element.attributes['display-name'] ?? '';
        return [
          DialogueBlock(
            speaker,
            _parseBlocks(element.nodes.where((node) => node != header)),
          ),
        ];
      };
    }
    if (element.localName == 'ck-cta-button' ||
        classes.contains('ck-cta-button')) {
      final link =
          _attribute(element, 'data-href') ??
          _attribute(element, 'href') ??
          _attribute(element.querySelector('a'), 'href');
      final label = element.text.trim();
      if (link != null && label.isNotEmpty) {
        return () => [ButtonBlock(label, link)];
      }
    }
    if (classes.any((name) => name.startsWith('arb-custom-script-'))) {
      return () => _parseChoices(element);
    }
    if (_attribute(element, 'data-iframe-widget-id') case final id?) {
      return () => [
        WidgetBlock(id, title: element.attributes['title']?.trim() ?? ''),
      ];
    }
    if (_attribute(element, 'data-elicit-id') case final id?) {
      return () => [PredictionBlock(id)];
    }
    if (_attribute(element, 'data-review-results') case final results?) {
      final table = _parseReviewResults(results);
      if (table != null) return () => [table];
    }
    if (element.attributes['data-oembed-url'] case final url?) {
      return () => [EmbedBlock(ApiConfig.mediaUrl(url))];
    }
    // Interactive widgets the app cannot draw identify themselves by a data
    // attribute holding the address.
    if (element.attributes['data-href'] case final url?
        when element.text.trim().isEmpty) {
      return () => [EmbedBlock(ApiConfig.mediaUrl(url))];
    }
    return null;
  }

  /// The question that starts the wiki's guide to Bayes' rule.
  ///
  /// Under each answer, the source lists the topics it asks for or rules out.
  /// The site turns those into a path through the wiki, with the same rules as
  /// here, and so an answer becomes a link to where its path begins.
  List<ContentBlock> _parseChoices(dom.Element element) {
    for (final answer in element.querySelectorAll('li')) {
      final conditions = [
        for (final item in answer.querySelectorAll('li'))
          if (_condition.firstMatch(item.text.trim()) case final match?)
            (item: item, isWanted: match.group(1)!.isEmpty),
      ];
      if (conditions.isEmpty) continue;
      final wanted = {
        for (final (:item, :isWanted) in conditions)
          if (isWanted)
            for (final link in item.querySelectorAll('a'))
              ?link.attributes['href']?.split('/').last,
      };
      final start = switch ((
        wanted.contains('bayes-rule-and-its-different-forms'),
        wanted.contains('bayes-rule-and-its-implications'),
      )) {
        (true, true) => '/w/61b',
        (true, false) => '/w/bayes-rule?lens=high-speed-intro-to-bayes-s-rule',
        (false, true) => '/w/62f',
        (false, false) => '/w/62c',
      };
      for (final (:item, isWanted: _) in conditions) {
        item.remove();
      }
      for (final list in answer.querySelectorAll('ul')) {
        if (list.children.isEmpty) list.remove();
      }
      final link = dom.Element.tag('a')..attributes['href'] = start;
      (answer.children.length == 1 ? answer.children[0] : answer)
        ..reparentChildren(link)
        ..append(link);
    }
    return _parseBlocks(element.nodes);
  }

  static final _condition = RegExp('^(-?)wants:');

  ListBlock _parseList(dom.Element element) {
    final items = <List<ContentBlock>>[];
    var loose = <dom.Node>[];

    // Lists and text directly in a list are invalid but common; they belong to
    // the item before them.
    void addLoose() {
      final content = _parseBlocks(loose);
      loose = [];
      if (content.isEmpty) return;
      if (items.isEmpty) {
        items.add([...content]);
      } else {
        items.last.addAll(content);
      }
    }

    for (final child in element.nodes) {
      if (child is! dom.Element || child.localName != 'li') {
        loose.add(child);
        continue;
      }
      addLoose();
      final content = _parseBlocks(child.nodes).toList();
      if (content.isEmpty) continue;
      // Newer editors wrap a nested list in an item of its own.
      final isOnlyList = content.every((block) => block is ListBlock);
      if (isOnlyList && items.isNotEmpty) {
        items.last.addAll(content);
      } else {
        items.add(content);
      }
    }
    addLoose();
    return ListBlock(
      items,
      isOrdered: element.localName == 'ol',
      start:
          int.tryParse(element.attributes['start'] ?? '') ??
          int.tryParse(
            element.children.firstOrNull?.attributes['value'] ?? '',
          ) ??
          1,
    );
  }

  DetailsBlock _parseDetails(dom.Element element) {
    final summary =
        element.children
            .where((child) => child.localName == 'summary')
            .firstOrNull ??
        element.querySelector('.detailsBlockTitle');
    final title = _InlineBuilder();
    if (summary != null) {
      for (final node in summary.nodes) {
        _collectInline(node, title, TextMarks.none, null);
      }
    }
    return DetailsBlock(
      _flow(title.finish()),
      _parseBlocks(element.nodes.where((node) => node != summary)),
      isOpen: element.attributes.containsKey('open'),
    );
  }

  List<ContentBlock> _parseFigure(dom.Element element) {
    final table = element.querySelector('table');
    final caption = element.querySelector('figcaption');
    TextFlow? captionFlow() => caption == null ? null : _caption(caption);

    if (table != null) {
      final parsed = _parseTable(table, caption: captionFlow);
      return parsed == null ? const [] : [parsed];
    }

    final images = element.querySelectorAll('img');
    if (images.isEmpty) {
      return _parseBlocks(element.nodes);
    }
    return [
      for (final (index, image) in images.indexed)
        ?_parseImage(
          image,
          widthFactor: _widthFactor(element),
          caption: index == images.length - 1 ? captionFlow() : null,
        ),
    ];
  }

  TextFlow? _caption(dom.Element element) {
    final builder = _InlineBuilder();
    for (final node in element.nodes) {
      _collectInline(node, builder, TextMarks.none, null);
    }
    final runs = builder.finish();
    return runs.isEmpty ? null : _flow(runs);
  }

  ImageBlock? _parseImage(
    dom.Element image, {
    double? widthFactor,
    TextFlow? caption,
    String? href,
  }) {
    final url = _attribute(image, 'src') ?? _attribute(image, 'data-src');
    if (url == null) return null;
    final width = double.tryParse(image.attributes['width'] ?? '');
    final height = double.tryParse(image.attributes['height'] ?? '');
    return ImageBlock(
      ApiConfig.mediaUrl(url),
      alt: image.attributes['alt'] ?? '',
      caption: caption,
      widthFactor: widthFactor ?? _widthFactor(image),
      aspectRatio: width != null && height != null && width > 0 && height > 0
          ? width / height
          : null,
      href: href ?? _enclosingLink(image),
    );
  }

  TableBlock? _parseTable(
    dom.Element element, {
    TextFlow? Function()? caption,
  }) {
    final rows = [
      for (final row in element.querySelectorAll('tr'))
        // Skip the rows of tables within this one.
        if (_closest(row, 'table') == element)
          [
            for (final cell in row.children)
              if (cell.localName == 'td' || cell.localName == 'th')
                TableCell(
                  _parseBlocks(
                    cell.nodes,
                    align: _alignOf(cell) ?? ContentAlign.start,
                  ),
                  isHeader: cell.localName == 'th',
                  columnSpan: _span(cell, 'colspan'),
                  rowSpan: _span(cell, 'rowspan'),
                ),
          ],
    ].where((row) => row.isNotEmpty).toList();
    if (rows.isEmpty) return null;
    final ownCaption = element.children
        .where((child) => child.localName == 'caption')
        .firstOrNull;
    return TableBlock(
      rows,
      caption:
          caption?.call() ?? (ownCaption == null ? null : _caption(ownCaption)),
    );
  }

  /// The table of winners in posts about the site's annual review, which the
  /// post itself only holds the data of.
  TableBlock? _parseReviewResults(String source) {
    final Object? results;
    try {
      final data = jsonDecode(source);
      results = data is Map ? data['results'] : null;
    } on FormatException {
      return null;
    }
    if (results is! List) return null;
    TableCell cell(List<TextRun> runs) => TableCell([
      ParagraphBlock(
        _flow([for (final run in runs) _InlinePiece(run)]),
      ),
    ]);
    final rows = [
      for (final result in results.whereType<Map<String, dynamic>>())
        if (result['title'] case final String title)
          [
            cell([TextRun('${result['rank'] ?? ''}')]),
            cell([
              TextRun(
                title,
                href: switch (result['postUrl']) {
                  final String url => url,
                  _ => null,
                },
              ),
              TextRun('  ${_authors(result)}'),
            ]),
          ],
    ];
    return rows.isEmpty ? null : TableBlock(rows);
  }

  static String _authors(Map<String, dynamic> result) {
    final others = result['coauthorNames'];
    return [
      ?result['authorName'],
      if (others is List) ...others,
    ].join(', ');
  }

  static int _span(dom.Element cell, String name) =>
      (int.tryParse(cell.attributes[name] ?? '') ?? 1).clamp(1, 100);

  /// Consecutive spoiler paragraphs are one spoiler to the reader.
  static List<ContentBlock> _mergeSpoilers(List<ContentBlock> blocks) {
    if (blocks.whereType<SpoilerBlock>().length < 2) return blocks;
    final merged = <ContentBlock>[];
    for (final block in blocks) {
      if (block is SpoilerBlock && merged.lastOrNull is SpoilerBlock) {
        final previous = merged.removeLast() as SpoilerBlock;
        merged.add(SpoilerBlock([...previous.children, ...block.children]));
      } else {
        merged.add(block);
      }
    }
    return merged;
  }

  // ------------------------------------------------------------- footnotes

  static bool _isFootnoteSection(dom.Element element) {
    final classes = element.classes;
    return classes.contains('footnotes') ||
        classes.contains('footnotes-sep') ||
        classes.contains('footnote-section') ||
        (classes.contains('footnote') && element.localName == 'div') ||
        element.attributes.containsKey('data-footnote-section');
  }

  /// Whether there were any.
  bool _readFootnotes(dom.Element section) {
    final items = section.localName == 'li'
        ? [section]
        : section
              .querySelectorAll('li')
              .where(
                (item) =>
                    item.id.startsWith('fn') ||
                    item.classes.contains('footnote-item'),
              )
              .toList();
    for (final (index, item) in items.indexed) {
      item
          .querySelectorAll('.footnote-back-link, .footnote-backref')
          .forEach(_remove);
      _isInFootnote = true;
      final children = _parseBlocks(item.nodes);
      _isInFootnote = false;
      _footnotes[_footnoteKey(item.id)] = Footnote(
        label: item.attributes['data-footnote-index'] ?? '${index + 1}',
        children: children,
      );
    }
    return items.isNotEmpty;
  }

  static void _remove(dom.Node node) => node.remove();

  /// `#fnabc`, `fn-abc` and `fn:abc` all name the same note, depending on the
  /// editor; the stored key is whatever follows the prefix.
  static String _footnoteKey(String id) =>
      id.replaceFirst(RegExp('^#?fn[-:]?'), '');

  static FootnoteRun? _footnoteReference(dom.Element element) {
    final classes = element.classes;
    final isReference =
        classes.contains('footnote-reference') ||
        classes.contains('footnote-ref') ||
        element.attributes.containsKey('data-footnote-reference');
    if (!isReference) return null;
    final href = element.localName == 'a'
        ? element.attributes['href']
        : element.querySelector('a')?.attributes['href'];
    final id = href ?? element.attributes['data-footnote-id'];
    if (id == null) return null;
    return FootnoteRun(
      _footnoteKey(id),
      element.text.replaceAll(RegExp(r'[\[\]\s]'), ''),
    );
  }

  // ---------------------------------------------------------------- inline

  void _collectInline(
    dom.Node node,
    _InlineBuilder out,
    TextMarks marks,
    String? href,
  ) {
    if (node is dom.Text) {
      out.addText(node.text, marks, href);
      return;
    }
    if (node is! dom.Element || _ignoredElements.contains(node.localName)) {
      return;
    }

    final math = _mathSource(node);
    if (math != null) {
      if (_isBlankMath(node)) return;
      if (math.isDisplay) {
        out.addBlock(MathBlock(math.tex));
      } else {
        out.add(MathRun(math.tex, href: href));
      }
      return;
    }
    final footnote = _footnoteReference(node);
    if (footnote != null) {
      out.add(footnote);
      return;
    }

    switch (node.localName) {
      case 'br':
        out.addLineBreak(marks, href);
      case 'img':
        final height = double.tryParse(node.attributes['height'] ?? '');
        final width = double.tryParse(node.attributes['width'] ?? '');
        final isSmall =
            (height != null && height <= 40) || (width != null && width <= 40);
        final image = _parseImage(node, href: href);
        if (image == null) return;
        if (isSmall) {
          out.add(
            ImageRun(image.url, alt: image.alt, height: height, href: href),
          );
        } else {
          out.addBlock(image);
        }
      case 'svg':
        out.addBlock(DrawingBlock(node.outerHtml));
      case 'a':
        final target = node.attributes['href'];
        for (final child in node.nodes) {
          _collectInline(child, out, marks, target ?? href);
        }
      default:
        final combined = marks | _marksOf(node);
        for (final child in node.nodes) {
          _collectInline(child, out, combined, href);
        }
        // Block elements can still turn up here, inside a summary say.
        if (_blockElements.contains(node.localName)) {
          out.addText(' ', marks, href);
        }
    }
  }

  static TextMarks _marksOf(dom.Element element) {
    var marks = switch (element.localName) {
      'b' || 'strong' => TextMarks.bold,
      'i' || 'em' || 'cite' || 'dfn' || 'var' => TextMarks.italic,
      's' || 'strike' || 'del' => TextMarks.strike,
      'u' || 'ins' => TextMarks.underline,
      'code' || 'kbd' || 'samp' || 'tt' => TextMarks.code,
      'sup' => TextMarks.superscript,
      'sub' => TextMarks.subscript,
      _ => TextMarks.none,
    };
    final style = element.attributes['style'];
    if (style != null) {
      if (RegExp(r'font-weight:\s*(bold|[6-9]00)').hasMatch(style)) {
        marks |= TextMarks.bold;
      }
      if (RegExp(r'font-style:\s*italic').hasMatch(style)) {
        marks |= TextMarks.italic;
      }
      if (RegExp('text-decoration[^;]*line-through').hasMatch(style)) {
        marks |= TextMarks.strike;
      }
    }
    return marks;
  }

  /// Splits inline pieces into paragraphs around anything that needs a block
  /// of its own: display mathematics and full-size images.
  Iterable<ContentBlock> _paragraphs(
    List<_Piece> pieces,
    ContentAlign align,
  ) sync* {
    var text = <_Piece>[];
    Iterable<ContentBlock> flush() sync* {
      final pending = text;
      text = [];
      if (_inlineRuns(pending).isNotEmpty) {
        yield ParagraphBlock(_flow(pending), align: align);
      }
    }

    for (final piece in pieces) {
      switch (piece) {
        case _InlinePiece():
          text.add(piece);
        case _BlockPiece(:final block):
          yield* flush();
          yield block;
      }
    }
    yield* flush();
  }

  static List<Inline> _trim(List<Inline> runs) {
    final result = Queue.of(runs);
    while (result.isNotEmpty) {
      final first = result.first;
      if (first is! TextRun) break;
      final text = first.text.trimLeft();
      if (text == first.text) break;
      result.removeFirst();
      if (text.isNotEmpty) result.addFirst(first.withText(text));
    }
    while (result.isNotEmpty) {
      final last = result.last;
      if (last is! TextRun) break;
      final text = last.text.trimRight();
      if (text == last.text) break;
      result.removeLast();
      if (text.isNotEmpty) result.addLast(last.withText(text));
    }
    return result.toList();
  }

  /// The pieces as running text. Where only text fits, such as a caption,
  /// blocks shrink to their inline equivalents.
  static List<Inline> _inlineRuns(List<_Piece> pieces) => _trim([
    for (final piece in pieces)
      switch (piece) {
        _InlinePiece(:final inline) => inline,
        _BlockPiece(block: MathBlock(:final tex)) => MathRun(tex),
        _BlockPiece(block: ImageBlock(:final url, :final alt, :final href)) =>
          ImageRun(url, alt: alt, href: href),
        _BlockPiece() => const TextRun(' '),
      },
  ]);

  TextFlow _flow(List<_Piece> pieces) {
    final runs = _inlineRuns(pieces);
    if (_isInFootnote) return TextFlow(runs, index: -1);
    final flow = TextFlow(runs, index: _flows.length);
    _flows.add(flow);
    return flow;
  }

  // ----------------------------------------------------------- mathematics

  static bool _isMath(dom.Element element) =>
      element.localName == 'mjx-container' ||
      element.classes.contains('math-tex') ||
      element.classes.contains('mjpage') ||
      element.classes.contains('mjx-chtml');

  /// Recovers TeX from rendered MathJax, which keeps the source in an
  /// accessibility label.
  static ({String tex, bool isDisplay})? _mathSource(dom.Element element) {
    if (!_isMath(element)) return null;
    final labelled = element.attributes.containsKey('aria-label')
        ? element
        : element.querySelector('[aria-label]');
    final tex = labelled?.attributes['aria-label'];
    if (tex == null || tex.trim().isEmpty) {
      final plain = _plainMath(element);
      // Drawn from glyphs that only the site's style sheet knows.
      return plain == null && element.text.trim().isEmpty
          ? (tex: '', isDisplay: false)
          : plain;
    }
    final container = element.localName == 'mjx-container'
        ? element
        : element.querySelector('mjx-container');
    return (
      tex: tex.trim(),
      isDisplay:
          container?.attributes['display'] == 'true' ||
          element.classes.contains('mjpage__block') ||
          element.classes.contains('MJXc-display') ||
          element.querySelector('.MJXc-display') != null,
    );
  }

  /// A formula that the author left empty, and that shows as nothing.
  static bool _isBlankMath(dom.Element element) {
    final label =
        element.attributes['aria-label'] ??
        element.querySelector('[aria-label]')?.attributes['aria-label'];
    return label != null &&
        label.trim().isEmpty &&
        element.text.trim().isEmpty &&
        element.querySelector('mjx-c') == null;
  }

  /// TeX that was never rendered, still wrapped in its delimiters.
  static ({String tex, bool isDisplay})? _plainMath(dom.Element element) {
    final text = element.text.trim();
    for (final (open, close, isDisplay) in const [
      (r'\(', r'\)', false),
      (r'\[', r'\]', true),
      (r'$$', r'$$', true),
    ]) {
      if (text.length > open.length + close.length &&
          text.startsWith(open) &&
          text.endsWith(close)) {
        return (
          tex: text.substring(open.length, text.length - close.length).trim(),
          isDisplay: isDisplay,
        );
      }
    }
    return null;
  }

  // --------------------------------------------------------------- headings

  /// The site also lists a paragraph that is bold from start to finish.
  static ContentHeading? _headingFor(ContentBlock block, int index) {
    final (flow, level) = switch (block) {
      HeadingBlock(:final flow, :final level) => (flow, level),
      ParagraphBlock(:final flow)
          when flow.runs.every(
                (run) => run is TextRun && run.marks.has(TextMarks.bold),
              ) &&
              flow.plainText.length < 120 =>
        (flow, 7),
      _ => (null, 0),
    };
    if (flow == null) return null;
    final title = flow.plainText.replaceAll(_placeholders, '').trim();
    if (title.isEmpty) return null;
    return ContentHeading(title: title, level: level, block: index);
  }

  /// The id the site gives a heading, which links to sections of a post use.
  static String _anchorFor(String title, Set<String> used) {
    final anchor = title.replaceAll(RegExp('[^A-Za-z0-9_]'), '_');
    if (!const {'top', 'comments'}.contains(anchor) && used.add(anchor)) {
      return anchor;
    }
    var suffix = 1;
    while (!used.add('$anchor$suffix')) {
      suffix++;
    }
    return '$anchor$suffix';
  }

  static final _placeholders = RegExp('[\uFFFC\n]+');

  /// Posts start at any heading level and skip some; renumber from zero.
  static List<ContentHeading> _normaliseLevels(List<ContentHeading> headings) {
    final levels = headings.map((heading) => heading.level).toSet().toList()
      ..sort();
    return [
      for (final heading in headings)
        ContentHeading(
          title: heading.title,
          level: levels.indexOf(heading.level),
          block: heading.block,
        ),
    ];
  }

  // ---------------------------------------------------------------- helpers

  /// Finds which of the top-level [blocks] holds [flow].
  static int _blockContaining(
    TextFlow flow,
    List<ContentBlock> blocks, {
    required int from,
  }) {
    for (var index = from; index < blocks.length; index++) {
      if (flowsIn(blocks[index]).any((other) => identical(other, flow))) {
        return index;
      }
    }
    return blocks.isEmpty ? 0 : blocks.length - 1;
  }

  static ContentAlign? _alignOf(dom.Element element) {
    if (element.localName == 'center') return ContentAlign.center;
    final style = element.attributes['style'];
    final value = style == null
        ? element.attributes['align']
        : RegExp(r'text-align:\s*(\w+)').firstMatch(style)?.group(1);
    return switch (value) {
      'center' => ContentAlign.center,
      'right' || 'end' => ContentAlign.end,
      _ => null,
    };
  }

  static double? _widthFactor(dom.Element element) {
    final match = RegExp(
      r'(?:^|;|\s)width:\s*([\d.]+)%',
    ).firstMatch(element.attributes['style'] ?? '');
    final percent = double.tryParse(match?.group(1) ?? '');
    if (percent == null || percent <= 0) return null;
    return (percent / 100).clamp(0.05, 1);
  }

  static String _codeText(dom.Element element) {
    final buffer = StringBuffer();
    void visit(dom.Node node) {
      if (node is dom.Text) {
        buffer.write(node.text);
      } else if (node is dom.Element && node.localName == 'br') {
        buffer.write('\n');
      } else {
        node.nodes.forEach(visit);
      }
    }

    visit(element);
    return buffer.toString().replaceAll(RegExp(r'^\n+|\s+$'), '');
  }

  static Iterable<String> _idsWithin(dom.Element element) sync* {
    for (final name in const ['id', 'data-internal-id', 'name']) {
      if (_attribute(element, name) case final id?) yield id;
    }
    for (final child in element.children) {
      yield* _idsWithin(child);
    }
  }

  static dom.Element? _closest(dom.Element element, String name) {
    var current = element.parent;
    while (current != null && current.localName != name) {
      current = current.parent;
    }
    return current;
  }

  static String? _enclosingLink(dom.Element element) =>
      _closest(element, 'a')?.attributes['href'];

  static String? _attribute(dom.Element? element, String name) {
    final value = element?.attributes[name]?.trim();
    return value == null || value.isEmpty ? null : value;
  }
}

/// The text at the start of [document], up to about [length] characters. What
/// readers have to ask for, such as a spoiler, is left out.
String beginningOf(ContentDocument document, {required int length}) {
  final text = StringBuffer();
  for (final flow in document.blocks.expand(_openFlowsIn)) {
    if (text.length > length) break;
    text.write('${flow.plainText} ');
  }
  // A formula leaves a placeholder.
  return '$text'.replaceAll('\uFFFC', '').trim();
}

/// The flows within [block] that can be read without opening anything.
Iterable<TextFlow> _openFlowsIn(ContentBlock block) => switch (block) {
  SpoilerBlock() => const [],
  DetailsBlock(:final title, isOpen: false) => [title],
  DetailsBlock(:final title, :final children) => [
    title,
    ...children.expand(_openFlowsIn),
  ],
  ListBlock(:final items) => items.expand(
    (item) => item.expand(_openFlowsIn),
  ),
  QuoteBlock(:final children) ||
  ModelTextBlock(:final children) ||
  DialogueBlock(:final children) => children.expand(_openFlowsIn),
  TableBlock(:final rows) =>
    rows
        .expand((row) => row)
        .expand((cell) => cell.children.expand(_openFlowsIn)),
  _ => flowsIn(block),
};

/// Every flow within [block], in reading order.
Iterable<TextFlow> flowsIn(ContentBlock block) sync* {
  switch (block) {
    case ParagraphBlock(:final flow) || HeadingBlock(:final flow):
      yield flow;
    case ListBlock(:final items):
      for (final item in items) {
        yield* item.expand(flowsIn);
      }
    case QuoteBlock(:final children) ||
        SpoilerBlock(:final children) ||
        ModelTextBlock(:final children) ||
        DialogueBlock(:final children):
      yield* children.expand(flowsIn);
    case DetailsBlock(:final title, :final children):
      yield title;
      yield* children.expand(flowsIn);
    case ImageBlock(:final caption):
      if (caption != null) yield caption;
    case TableBlock(:final rows, :final caption):
      for (final row in rows) {
        for (final cell in row) {
          yield* cell.children.expand(flowsIn);
        }
      }
      if (caption != null) yield caption;
    case CodeBlock() ||
        MathBlock() ||
        DividerBlock() ||
        EmbedBlock() ||
        WidgetBlock() ||
        PredictionBlock() ||
        DrawingBlock() ||
        ButtonBlock():
      break;
  }
}

/// What inline markup can turn out to hold: text, or a block that will split
/// the paragraph around it.
sealed class _Piece {
  const _Piece();
}

final class _InlinePiece extends _Piece {
  const _InlinePiece(this.inline);

  final Inline inline;
}

final class _BlockPiece extends _Piece {
  const _BlockPiece(this.block);

  final ContentBlock block;
}

/// Accumulates inline content, collapsing white space the way a browser does.
class _InlineBuilder {
  final List<_Piece> _pieces = [];

  /// Whether what has been added so far ends in a collapsible space, or is
  /// empty, in which case more leading space is dropped.
  bool _endsInSpace = true;

  // Non-breaking spaces are deliberately not matched.
  static final _whitespace = RegExp(r'[ \t\r\n\f]+');

  void addText(String source, TextMarks marks, String? href) {
    var text = source.replaceAll(_whitespace, ' ');
    if (_endsInSpace && text.startsWith(' ')) text = text.substring(1);
    if (text.isEmpty) return;
    _endsInSpace = text.endsWith(' ');
    _append(text, marks, href);
  }

  void addLineBreak(TextMarks marks, String? href) {
    _append('\n', marks, href);
    _endsInSpace = true;
  }

  void add(Inline inline) {
    _pieces.add(_InlinePiece(inline));
    _endsInSpace = false;
  }

  void addBlock(ContentBlock block) {
    _pieces.add(_BlockPiece(block));
    _endsInSpace = true;
  }

  void _append(String text, TextMarks marks, String? href) {
    if (_pieces.lastOrNull
        case _InlinePiece(
          inline: final TextRun last,
        )
        when last.marks == marks && last.href == href) {
      _pieces.last = _InlinePiece(last.withText(last.text + text));
    } else {
      _pieces.add(_InlinePiece(TextRun(text, marks: marks, href: href)));
    }
  }

  List<_Piece> finish() => _pieces;
}
