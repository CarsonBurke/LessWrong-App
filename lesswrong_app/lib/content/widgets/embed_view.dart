import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/content/widgets/content_scope.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Third-party content embedded in a post.
///
/// Nothing is loaded from the third party until the reader asks: embeds are
/// slow, heavy, and track people.
class EmbedView extends StatelessWidget {
  const EmbedView(this.embed, {super.key});

  final EmbedBlock embed;

  @override
  Widget build(BuildContext context) => embed.youtubeId != null
      ? _YoutubePreview(embed)
      : _InteractiveEmbed(embed);
}

class _YoutubePreview extends StatelessWidget {
  const _YoutubePreview(this.embed);

  final EmbedBlock embed;

  @override
  Widget build(BuildContext context) {
    final id = embed.youtubeId!;
    return Semantics(
      button: true,
      label: context.l10n.playVideo,
      child: GestureDetector(
        // Opens in the YouTube app when there is one.
        onTap: () => ContentScope.of(
          context,
        ).onLinkTap?.call('https://www.youtube.com/watch?v=$id'),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppSpacing.radius),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CachedNetworkImage(
                  imageUrl: 'https://i.ytimg.com/vi/$id/hqdefault.jpg',
                  fit: BoxFit.cover,
                  errorWidget: (_, _, _) =>
                      const ColoredBox(color: Colors.black),
                ),
                const Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(AppSpacing.md),
                      child: Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 40,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InteractiveEmbed extends StatelessWidget {
  const _InteractiveEmbed(this.embed);

  final EmbedBlock embed;

  @override
  Widget build(BuildContext context) {
    final uri = Uri.tryParse(embed.url);
    return _LiveContent(
      title: embed.title,
      origin: uri?.host ?? '',
      load: uri == null || !uri.isScheme('https')
          ? null
          : (controller) => controller.loadRequest(uri),
      onOpen: () => ContentScope.of(context).onLinkTap?.call(embed.url),
    );
  }
}

/// A widget the author wrote for the post.
class WidgetView extends StatelessWidget {
  const WidgetView(this.widget, {super.key});

  final WidgetBlock widget;

  /// Fits the widget to the screen, and gives it the page's colours where it
  /// does not choose its own.
  static String _page(String html, AppPalette palette) {
    String css(Color color) =>
        '#${(color.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0')}';
    final scheme = palette.brightness == Brightness.dark ? 'dark' : 'light';
    return '''
<!doctype html>
<meta name="viewport" content="width=device-width, initial-scale=1">
<style>
  :root { color-scheme: $scheme; }
  body {
    margin: 0;
    background: ${css(palette.surface)};
    color: ${css(palette.text)};
    font-family: sans-serif;
  }
</style>
$html''';
  }

  @override
  Widget build(BuildContext context) {
    final palette = ContentScope.of(context).theme.palette;
    return _LiveContent(
      title: widget.title,
      home: Uri.parse('about:blank'),
      load: (controller) async {
        final html = await getIt<PostsRepository>().fetchWidget(widget.id);
        // Without an address of its own, it can reach nobody's cookies.
        await controller.loadHtmlString(_page(html, palette));
      },
    );
  }
}

/// Something that runs in a web view, once the reader has asked for it.
class _LiveContent extends StatefulWidget {
  const _LiveContent({
    required this.title,
    required this.load,
    this.origin = '',
    this.home,
    this.onOpen,
  });

  final String title;

  /// Whose it is, if not the author's.
  final String origin;

  /// Where it stays. `null` for wherever loading it leads.
  final Uri? home;
  final Future<void> Function(WebViewController controller)? load;

  /// Opens it outside the app.
  final VoidCallback? onOpen;

  @override
  State<_LiveContent> createState() => _LiveContentState();
}

class _LiveContentState extends State<_LiveContent>
    with AutomaticKeepAliveClientMixin {
  WebViewController? _controller;
  bool _isLoading = false;

  // Recreating a web view while scrolling is slow and loses its state.
  @override
  bool get wantKeepAlive => _controller != null;

  late Uri? _home = widget.home;
  DateTime _touchedAt = DateTime(0);

  /// Keeps it to its own site, as nothing would show that it had left. A link
  /// the reader follows opens outside the post; anything else is refused.
  NavigationDecision _onNavigation(NavigationRequest request) {
    final home = _home;
    final uri = Uri.tryParse(request.url);
    if (!request.isMainFrame ||
        home == null ||
        (uri != null && uri.scheme == home.scheme && uri.host == home.host)) {
      return NavigationDecision.navigate;
    }
    final isFollowed =
        DateTime.now().difference(_touchedAt) < const Duration(seconds: 2);
    if (isFollowed && mounted) {
      ContentScope.of(context).onLinkTap?.call(request.url);
    }
    return NavigationDecision.prevent;
  }

  Future<void> _load() async {
    final controller = WebViewController();
    setState(() => _isLoading = true);
    try {
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: _onNavigation,
          onPageFinished: (url) => _home ??= Uri.tryParse(url),
        ),
      );
      await widget.load!(controller);
      if (!mounted) return;
      setState(() => _controller = controller);
      updateKeepAlive();
    } on ApiException catch (error) {
      if (mounted) context.showFailure(error);
    }
    if (mounted) setState(() => _isLoading = false);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final controller = _controller;
    if (controller != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(AppSpacing.radius),
        child: SizedBox(
          height: 420,
          child: Listener(
            onPointerUp: (_) => _touchedAt = DateTime.now(),
            child: WebViewWidget(
              controller: controller,
              // Sideways drags and taps go to the embed; vertical ones keep
              // scrolling the page, so nobody gets stuck.
              gestureRecognizers: const {
                Factory<OneSequenceGestureRecognizer>(
                  HorizontalDragGestureRecognizer.new,
                ),
                Factory<OneSequenceGestureRecognizer>(
                  TapGestureRecognizer.new,
                ),
              },
            ),
          ),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.title.isEmpty ? context.l10n.embedTitle : widget.title,
              style: theme.textTheme.titleSmall,
            ),
            if (widget.origin.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xxs),
              Text(widget.origin, style: theme.textTheme.bodySmall),
            ],
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                OutlinedButton(
                  onPressed: _isLoading || widget.load == null ? null : _load,
                  child: Text(context.l10n.embedLoad),
                ),
                if (widget.onOpen case final onOpen?)
                  TextButton(
                    onPressed: onOpen,
                    child: Text(context.l10n.openInBrowser),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
