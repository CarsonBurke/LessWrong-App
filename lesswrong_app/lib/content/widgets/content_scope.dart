import 'package:flutter/widgets.dart';
import 'package:lesswrong_app/content/content_highlight.dart';
import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/theme/theme.dart';

/// What a block needs to know about the document around it.
class ContentScope extends InheritedWidget {
  ContentScope({
    required this.document,
    required this.theme,
    required super.child,
    this.highlights = const [],
    this.onLinkTap,
    this.onLinkLongPress,
    this.onAnchorTap,
    this.onHighlightTap,
    super.key,
  }) : _highlightsByFlow = _group(highlights);

  static ContentScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<ContentScope>()!;

  final ContentDocument document;
  final ContentTheme theme;
  final List<ContentHighlight> highlights;
  final ValueChanged<String>? onLinkTap;
  final ValueChanged<String>? onLinkLongPress;

  /// A link to elsewhere in the same document, with its block index.
  final ValueChanged<int>? onAnchorTap;
  final ValueChanged<ContentHighlight>? onHighlightTap;

  final Map<int, List<ContentHighlight>> _highlightsByFlow;

  List<ContentHighlight> highlightsFor(TextFlow flow) =>
      _highlightsByFlow[flow.index] ?? const [];

  static Map<int, List<ContentHighlight>> _group(
    List<ContentHighlight> highlights,
  ) {
    final groups = <int, List<ContentHighlight>>{};
    for (final highlight in highlights) {
      groups.putIfAbsent(highlight.flow, () => []).add(highlight);
    }
    return groups;
  }

  /// The same surroundings with different typography.
  ContentScope restyled(ContentTheme theme, {required Widget child}) =>
      ContentScope(
        document: document,
        theme: theme,
        highlights: highlights,
        onLinkTap: onLinkTap,
        onLinkLongPress: onLinkLongPress,
        onAnchorTap: onAnchorTap,
        onHighlightTap: onHighlightTap,
        child: child,
      );

  // Callbacks are not compared: they are looked up when used.
  @override
  bool updateShouldNotify(ContentScope oldWidget) =>
      document != oldWidget.document ||
      theme != oldWidget.theme ||
      highlights != oldWidget.highlights;
}
