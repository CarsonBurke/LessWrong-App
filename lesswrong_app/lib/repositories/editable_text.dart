import 'package:html/dom.dart';
import 'package:html/parser.dart';
import 'package:lesswrong_app/api/api.dart';

/// How something on the site was written.
enum TextFormat {
  markdown,

  /// In the site's visual editor, without anything Markdown would lose.
  simpleRichText,

  /// In the site's visual editor, which is the only place to edit it.
  richText,
}

/// Something already on the site, to edit as Markdown.
class EditableText {
  const EditableText(this.markdown, {this.format = TextFormat.markdown});

  /// Reads a revision, or `null` if nothing was ever written.
  factory EditableText.fromJson(Json? revision) {
    if (revision == null) return const EditableText('');
    final original = revision.object('originalContents');
    final source = original?['data'];
    return EditableText(
      revision.string('markdown'),
      format: switch (original?.string('type')) {
        'markdown' => TextFormat.markdown,
        // All of these are kept as HTML.
        'lexical' || 'ckEditorMarkup' || 'html'
            when source is String && _isSimple(source) =>
          TextFormat.simpleRichText,
        _ => TextFormat.richText,
      },
    );
  }

  /// What [EditableText.fromJson] needs to know of a revision.
  static const fields = '_id markdown originalContents { type data }';

  final String markdown;
  final TextFormat format;

  /// The elements that come back from Markdown as they were, with the
  /// attributes that make no difference.
  static const _simpleElements = {
    'p': <String>{},
    'br': <String>{},
    'span': <String>{},
    'strong': <String>{},
    'b': <String>{},
    'em': <String>{},
    'i': <String>{},
    'a': {'href', 'rel', 'target', 'class', 'data-href'},
    'ul': <String>{},
    'ol': <String>{},
    'li': {'value', 'data-list-item-id'},
    'blockquote': <String>{},
    'h1': <String>{},
    'h2': <String>{},
    'h3': <String>{},
    'h4': <String>{},
    'hr': <String>{},
  };

  /// What the site's Markdown gives a meaning that it does not have in rich
  /// text, and does not escape: maths, super- and subscripts, and so on.
  static final _markup = RegExp(r'[$~^|]|:::|\\[(\[]');

  static final _harmlessStyle = RegExp(
    r'^\s*(white-space\s*:\s*[\w-]+\s*;?\s*)?$',
  );

  static bool _isSimple(String html) {
    final content = parseFragment(html);
    return !_markup.hasMatch(content.text ?? '') &&
        content.querySelectorAll('*').every(_isSimpleElement);
  }

  static bool _isSimpleElement(Element element) {
    final harmless = _simpleElements[element.localName];
    return harmless != null &&
        element.attributes.entries.every(
          (attribute) => switch (attribute.key) {
            'dir' => attribute.value == 'ltr' || attribute.value == 'auto',
            'style' => _harmlessStyle.hasMatch(attribute.value),
            final name => harmless.contains(name),
          },
        );
  }
}
