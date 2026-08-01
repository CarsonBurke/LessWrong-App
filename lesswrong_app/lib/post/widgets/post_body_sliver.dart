import 'package:flutter/material.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:lesswrong_app/post/widgets/html_content.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';

/// Renders a post body as a lazily built sliver.
///
/// A LessWrong post can be tens of thousands of words, and handing all of it
/// to a single `Html` widget forces the whole document to be laid out before
/// the first frame. Splitting the markup into small chunks lets the sliver
/// build only what is on screen.
class PostBodySliver extends StatefulWidget {
  const PostBodySliver({required this.html, super.key});

  final String html;

  @override
  State<PostBodySliver> createState() => _PostBodySliverState();
}

class _PostBodySliverState extends State<PostBodySliver> {
  late List<HtmlChunk> _chunks = parseHtmlChunks(widget.html);

  @override
  void didUpdateWidget(covariant PostBodySliver oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html) {
      _chunks = parseHtmlChunks(widget.html);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SliverList.builder(
      addAutomaticKeepAlives: false,
      itemCount: _chunks.length,
      itemBuilder: (context, index) => ReadableWidth(
        key: ValueKey(index),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: HtmlContent.fromElement(
            documentElement: _chunks[index].documentElement,
          ),
        ),
      ),
    );
  }
}

/// Number of top-level nodes rendered per chunk.
///
/// Small enough that a chunk lays out quickly, large enough that the list does
/// not churn through hundreds of tiny children.
@visibleForTesting
const htmlChunkSize = 6;

/// A serializable view used by tests plus the parsed DOM used by the renderer.
@visibleForTesting
class HtmlChunk {
  const HtmlChunk({required this.markup, required this.documentElement});

  final String markup;
  final dom.Element documentElement;
}

/// Splits [html] into chunks of whole top-level nodes.
///
/// Nodes are never split apart, so each chunk stays valid markup on its own.
@visibleForTesting
List<String> splitHtml(String html) {
  return parseHtmlChunks(html).map((chunk) => chunk.markup).toList();
}

/// Parses [html] once and groups its top-level nodes into renderable documents.
///
/// The earlier string-only implementation made `flutter_html` parse every
/// chunk again just as it entered the viewport. Retaining these elements moves
/// that work to the existing one-time split and removes a source of scroll
/// hitching on long posts.
@visibleForTesting
List<HtmlChunk> parseHtmlChunks(String html) {
  if (html.trim().isEmpty) return const [];

  final fragment = html_parser.parseFragment(html);
  final chunks = <HtmlChunk>[];
  final pendingNodes = <dom.Node>[];

  void flushChunk() {
    if (pendingNodes.isEmpty) return;

    final documentElement = dom.Element.tag('html');
    final body = dom.Element.tag('body');
    documentElement.append(body);
    pendingNodes.forEach(body.append);
    chunks.add(
      HtmlChunk(
        markup: body.innerHtml,
        documentElement: documentElement,
      ),
    );
    pendingNodes.clear();
  }

  // Appending a node moves it out of the fragment, hence the defensive copy.
  for (final node in List<dom.Node>.of(fragment.nodes)) {
    pendingNodes.add(node);
    if (pendingNodes.length >= htmlChunkSize) flushChunk();
  }

  flushChunk();
  return chunks;
}
