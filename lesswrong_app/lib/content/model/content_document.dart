import 'package:equatable/equatable.dart';

/// Character formatting, as a bit set.
extension type const TextMarks(int bits) {
  static const none = TextMarks(0);
  static const bold = TextMarks(1);
  static const italic = TextMarks(2);
  static const strike = TextMarks(4);
  static const underline = TextMarks(8);
  static const code = TextMarks(16);
  static const superscript = TextMarks(32);
  static const subscript = TextMarks(64);

  bool has(TextMarks mark) => bits & mark.bits != 0;
  TextMarks operator |(TextMarks other) => TextMarks(bits | other.bits);
}

/// A piece of running text.
sealed class Inline {
  const Inline({this.href});

  /// Where this piece links to.
  final String? href;

  /// What this contributes to [TextFlow.plainText]. Anything drawn as a widget
  /// is a single placeholder character, exactly as in Flutter's text layout,
  /// so offsets into the plain text are offsets into the paragraph.
  String get plainText;
}

const _placeholder = '\uFFFC';

final class TextRun extends Inline {
  const TextRun(this.text, {this.marks = TextMarks.none, super.href});

  final String text;
  final TextMarks marks;

  TextRun withText(String text) => TextRun(text, marks: marks, href: href);

  /// Raised and lowered text cannot be expressed by a text style, so it is
  /// drawn as a widget.
  bool get isShifted =>
      marks.has(TextMarks.superscript) || marks.has(TextMarks.subscript);

  @override
  String get plainText => isShifted ? _placeholder : text;
}

final class MathRun extends Inline {
  const MathRun(this.tex, {super.href});

  /// Empty if the source was lost, and all there is to say is that a formula
  /// belongs here.
  final String tex;

  @override
  String get plainText => _placeholder;
}

final class FootnoteRun extends Inline {
  const FootnoteRun(this.id, this.label);

  /// Key into [ContentDocument.footnotes].
  final String id;
  final String label;

  @override
  String get plainText => _placeholder;
}

/// A small image within a line of text, such as an emoji.
final class ImageRun extends Inline {
  const ImageRun(this.url, {this.alt = '', this.height, super.href});

  final String url;
  final String alt;
  final double? height;

  @override
  String get plainText => _placeholder;
}

/// A paragraph's worth of inline content.
class TextFlow {
  TextFlow(this.runs, {required this.index});

  final List<Inline> runs;

  /// Position among all flows in the document, in reading order. Highlights
  /// and search results refer to a flow by this number.
  final int index;

  late final String plainText = runs.map((run) => run.plainText).join();

  bool get isEmpty => runs.isEmpty;
}

enum ContentAlign { start, center, end }

/// A block of content. Pages are lists of these, built lazily.
sealed class ContentBlock {
  const ContentBlock();
}

final class ParagraphBlock extends ContentBlock {
  const ParagraphBlock(this.flow, {this.align = ContentAlign.start});

  final TextFlow flow;
  final ContentAlign align;
}

final class HeadingBlock extends ContentBlock {
  const HeadingBlock(this.level, this.flow);

  /// 1 to 6.
  final int level;
  final TextFlow flow;
}

final class ListBlock extends ContentBlock {
  const ListBlock(this.items, {this.isOrdered = false, this.start = 1});

  final List<List<ContentBlock>> items;
  final bool isOrdered;
  final int start;
}

final class QuoteBlock extends ContentBlock {
  const QuoteBlock(this.children);

  final List<ContentBlock> children;
}

final class CodeBlock extends ContentBlock {
  const CodeBlock(this.code);

  final String code;
}

final class ImageBlock extends ContentBlock {
  const ImageBlock(
    this.url, {
    this.alt = '',
    this.caption,
    this.widthFactor,
    this.aspectRatio,
    this.href,
  });

  final String url;
  final String alt;
  final TextFlow? caption;

  /// Share of the available width the author gave the image, from 0 to 1.
  final double? widthFactor;
  final double? aspectRatio;
  final String? href;

  /// Share of the width it gets on a phone, where small renditions chosen for
  /// a desktop would be unreadable.
  double get shownWidthFactor => switch (widthFactor) {
    final factor? when factor < 0.5 => factor * 1.6,
    final factor? => (factor * 1.25).clamp(0.0, 1.0),
    null => 1.0,
  };
}

final class MathBlock extends ContentBlock {
  const MathBlock(this.tex);

  /// Empty if the source was lost.
  final String tex;
}

class TableCell {
  const TableCell(
    this.children, {
    this.isHeader = false,
    this.columnSpan = 1,
    this.rowSpan = 1,
  });

  final List<ContentBlock> children;
  final bool isHeader;
  final int columnSpan;
  final int rowSpan;
}

final class TableBlock extends ContentBlock {
  const TableBlock(this.rows, {this.caption});

  final List<List<TableCell>> rows;
  final TextFlow? caption;
}

final class DividerBlock extends ContentBlock {
  const DividerBlock();
}

/// Content hidden until the reader asks for it.
final class SpoilerBlock extends ContentBlock {
  const SpoilerBlock(this.children);

  final List<ContentBlock> children;
}

/// A collapsible section.
final class DetailsBlock extends ContentBlock {
  const DetailsBlock(this.title, this.children, {this.isOpen = false});

  final TextFlow title;
  final List<ContentBlock> children;
  final bool isOpen;
}

/// Something interactive hosted elsewhere: a video, a chart, a prediction.
final class EmbedBlock extends ContentBlock {
  const EmbedBlock(this.url, {this.title = ''});

  final String url;
  final String title;

  /// What it is, as far as its address tells. Charts, markets and the like
  /// usually have their name at the end of theirs. Empty if there is none.
  String get name {
    if (title.isNotEmpty) return title;
    final uri = Uri.tryParse(url);
    if (uri == null) return '';
    final slug = uri.pathSegments.reversed.where(_slug.hasMatch).firstOrNull;
    if (slug == null) return '';
    final words = slug.replaceAll(RegExp('[-_]+'), ' ').trim();
    return '${words[0].toUpperCase()}${words.substring(1)}';
  }

  /// Two or more words, rather than an identifier that happens to have a
  /// hyphen in it.
  static final _slug = RegExp(r'^[a-zA-Z]{2,}(?:[-_]+(?:[a-zA-Z]+|\d{1,4}))+$');

  /// The video's id, if this is a YouTube video.
  String? get youtubeId {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    if (uri.host == 'youtu.be') return uri.pathSegments.firstOrNull;
    if (!uri.host.contains('youtube')) return null;
    final path = uri.pathSegments;
    if (path.length > 1 && (path[0] == 'embed' || path[0] == 'shorts')) {
      return path[1];
    }
    return uri.queryParameters['v'];
  }
}

/// A small program the author wrote for the post. The site keeps its source
/// apart from the post.
final class WidgetBlock extends ContentBlock {
  const WidgetBlock(this.id, {this.title = ''});

  final String id;
  final String title;
}

/// A question the site's readers put probabilities on.
final class PredictionBlock extends ContentBlock {
  const PredictionBlock(this.questionId);

  final String questionId;
}

/// A drawing that is part of the page.
final class DrawingBlock extends ContentBlock {
  const DrawingBlock(this.svg);

  final String svg;
}

/// Text the author marked as written by a language model.
final class ModelTextBlock extends ContentBlock {
  const ModelTextBlock(this.children, {this.model = ''});

  final List<ContentBlock> children;
  final String model;
}

/// One turn in a dialogue post.
final class DialogueBlock extends ContentBlock {
  const DialogueBlock(this.speaker, this.children);

  final String speaker;
  final List<ContentBlock> children;
}

final class ButtonBlock extends ContentBlock {
  const ButtonBlock(this.label, this.href);

  final String label;
  final String href;
}

class Footnote {
  const Footnote({required this.label, required this.children});

  final String label;
  final List<ContentBlock> children;
}

/// An entry in the table of contents.
class ContentHeading extends Equatable {
  const ContentHeading({
    required this.title,
    required this.level,
    required this.block,
  });

  final String title;

  /// Nesting depth from 0, relative to the headings that are actually used.
  final int level;

  /// Index into [ContentDocument.blocks].
  final int block;

  @override
  List<Object?> get props => [title, level, block];
}

/// A parsed post, comment or wiki page.
class ContentDocument {
  const ContentDocument({
    this.blocks = const [],
    this.footnotes = const {},
    this.headings = const [],
    this.anchors = const {},
    this.flows = const [],
  });

  static const empty = ContentDocument();

  final List<ContentBlock> blocks;
  final Map<String, Footnote> footnotes;
  final List<ContentHeading> headings;

  /// Element id to index into [blocks], for links within the page.
  final Map<String, int> anchors;

  /// Every [TextFlow], where a flow's index is its position, paired with the
  /// top-level block that contains it. Footnotes are not included.
  final List<({TextFlow flow, int block})> flows;

  bool get isEmpty => blocks.isEmpty;

  /// The block that the [fragment] of a link leads to, if there is one.
  int? blockAt(String fragment) {
    // Not everybody who writes a percent sign means an escape.
    if (_strayPercent.hasMatch(fragment)) return anchors[fragment];
    try {
      return anchors[Uri.decodeComponent(fragment)];
    } on FormatException {
      return anchors[fragment];
    }
  }

  static final _strayPercent = RegExp('%(?![0-9A-Fa-f]{2})');

  /// The text as a reader would hear or quote it.
  String get plainText =>
      flows.map((entry) => entry.flow.plainText).join('\n\n');
}

/// Every image within [block], in reading order. Those in spoilers are only
/// for who asks for them.
Iterable<ImageBlock> imagesIn(
  ContentBlock block, {
  bool withSpoilers = false,
}) {
  Iterable<ImageBlock> within(ContentBlock block) =>
      imagesIn(block, withSpoilers: withSpoilers);
  return switch (block) {
    final ImageBlock image => [image],
    QuoteBlock(:final children) ||
    DetailsBlock(:final children) ||
    ModelTextBlock(:final children) ||
    DialogueBlock(:final children) => children.expand(within),
    SpoilerBlock(:final children) when withSpoilers => children.expand(within),
    ListBlock(:final items) => items.expand((item) => item.expand(within)),
    _ => const [],
  };
}
