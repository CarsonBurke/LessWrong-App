import 'dart:async';

import 'package:lesswrong_app/content/content_highlight.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/content/widgets/content_block_view.dart';
import 'package:lesswrong_app/content/widgets/content_scope.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/navigation/link_preview_sheet.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Site HTML of moderate length: a comment, a message, a description.
class ContentView extends StatefulWidget {
  const ContentView(
    this.html, {
    this.theme,
    this.findHighlights,
    this.onHighlightTap,
    super.key,
  });

  final String html;

  /// Defaults to the compact setting used for comments.
  final ContentTheme? theme;
  final List<ContentHighlight> Function(ContentDocument document)?
  findHighlights;
  final ValueChanged<ContentHighlight>? onHighlightTap;

  @override
  State<ContentView> createState() => _ContentViewState();
}

class _ContentViewState extends State<ContentView> {
  /// The blocks that links in the text lead to.
  Map<int, GlobalKey> _targets = const {};
  ContentDocument? _document;

  void _show(int block) {
    final target = _targets[block]?.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(
      target,
      alignment: 0.15,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final document = getIt<ContentCache>().parse(widget.html);
    if (document != _document) {
      _document = document;
      _targets = {
        for (final block in document.anchors.values) block: GlobalKey(),
      };
    }
    return SiteContentScope(
      document: document,
      theme: widget.theme ?? ContentTheme.of(context).compact,
      highlights: widget.findHighlights?.call(document) ?? const [],
      onHighlightTap: widget.onHighlightTap,
      onAnchorTap: _show,
      child: ContentBlocks(document.blocks, keys: _targets),
    );
  }
}

/// A [ContentScope] whose links behave as they do everywhere in the app.
class SiteContentScope extends StatelessWidget {
  const SiteContentScope({
    required this.document,
    required this.theme,
    required this.child,
    this.highlights = const [],
    this.onHighlightTap,
    this.onAnchorTap,
    this.onLinkTap,
    super.key,
  });

  final ContentDocument document;
  final ContentTheme theme;
  final Widget child;
  final List<ContentHighlight> highlights;
  final ValueChanged<ContentHighlight>? onHighlightTap;
  final ValueChanged<int>? onAnchorTap;

  /// Gets to follow a link first, and tells whether it did.
  final bool Function(String href)? onLinkTap;

  @override
  Widget build(BuildContext context) => ContentScope(
    document: document,
    theme: theme,
    highlights: highlights,
    onHighlightTap: onHighlightTap,
    onAnchorTap: onAnchorTap,
    onLinkTap: (href) {
      if (onLinkTap?.call(href) ?? false) return;
      unawaited(openLink(context, href));
    },
    onLinkLongPress: (href) => unawaited(showLinkPreview(context, href)),
    child: child,
  );
}

/// Shows the start of something long, fading out where it was cut.
class ClippedContent extends StatefulWidget {
  const ClippedContent({
    required this.child,
    required this.maxHeight,
    this.clippedAction,
    super.key,
  });

  final Widget child;
  final double maxHeight;

  /// Shown underneath if anything was cut.
  final Widget? clippedAction;

  @override
  State<ClippedContent> createState() => _ClippedContentState();
}

class _ClippedContentState extends State<ClippedContent> {
  final _controller = ScrollController();
  bool _isClipped = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A scroll view that cannot be scrolled: it lays its child out at full
    // height, reports how much is hidden, and never overflows.
    final content = ConstrainedBox(
      constraints: BoxConstraints(maxHeight: widget.maxHeight),
      child: NotificationListener<ScrollMetricsNotification>(
        onNotification: (notification) {
          final isClipped = notification.metrics.maxScrollExtent > 1;
          if (isClipped != _isClipped) {
            setState(() => _isClipped = isClipped);
          }
          return true;
        },
        child: SingleChildScrollView(
          controller: _controller,
          physics: const NeverScrollableScrollPhysics(),
          child: widget.child,
        ),
      ),
    );
    final faded = ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.black,
          Colors.black,
          if (_isClipped) Colors.transparent else Colors.black,
        ],
        stops: const [0, 0.7, 1],
      ).createShader(bounds),
      child: content,
    );
    final action = widget.clippedAction;
    if (action == null) return faded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [faded, if (_isClipped) action],
    );
  }
}

/// A description that starts out short, with a way to read all of it.
class ExpandableContent extends StatefulWidget {
  const ExpandableContent(this.html, {this.maxHeight = 180, super.key});

  final String html;
  final double maxHeight;

  @override
  State<ExpandableContent> createState() => _ExpandableContentState();
}

class _ExpandableContentState extends State<ExpandableContent> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final content = ContentView(widget.html);
    if (_isExpanded) return SelectionArea(child: content);
    return ClippedContent(
      maxHeight: widget.maxHeight,
      clippedAction: Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          style: TextButton.styleFrom(padding: EdgeInsets.zero),
          onPressed: () => setState(() => _isExpanded = true),
          child: Text(context.l10n.readMore),
        ),
      ),
      child: content,
    );
  }
}
