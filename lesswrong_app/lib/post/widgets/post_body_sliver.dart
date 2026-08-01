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
  late List<String> _chunks = splitHtml(widget.html);

  @override
  void didUpdateWidget(covariant PostBodySliver oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.html != widget.html) {
      _chunks = splitHtml(widget.html);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SliverList.builder(
      itemCount: _chunks.length,
      itemBuilder: (context, index) => RepaintBoundary(
        child: ReadableWidth(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: HtmlContent(data: _chunks[index]),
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
const htmlChunkSize = 3;

/// Splits [html] into chunks of whole top-level nodes.
///
/// Nodes are never split apart, so each chunk stays valid markup on its own.
@visibleForTesting
List<String> splitHtml(String html) {
  if (html.trim().isEmpty) return const [];

  final fragment = html_parser.parseFragment(html);
  final chunks = <String>[];
  final buffer = StringBuffer();
  var nodesInChunk = 0;

  for (final node in fragment.nodes) {
    buffer.write(node is dom.Element ? node.outerHtml : node.text ?? '');
    nodesInChunk++;
    if (nodesInChunk >= htmlChunkSize) {
      chunks.add(buffer.toString());
      buffer.clear();
      nodesInChunk = 0;
    }
  }

  if (buffer.isNotEmpty) chunks.add(buffer.toString());
  return chunks;
}
