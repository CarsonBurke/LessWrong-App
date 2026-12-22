import 'dart:async';

import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/web_session.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/navigation/site_links.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// A page of the site itself, signed in as the app is, for the few things the
/// app has no page for.
class WebPage extends StatefulWidget {
  const WebPage(this.uri, {super.key});

  final Uri uri;

  @override
  State<WebPage> createState() => _WebPageState();
}

class _WebPageState extends State<WebPage> {
  late final WebViewController _controller = WebViewController();
  int _progress = 0;
  String _title = '';
  ApiException? _failure;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    // Other web views, such as embeds, share its cookies.
    unawaited(getIt<WebSession>().clear());
    super.dispose();
  }

  Future<void> _start() async {
    // The session only ever goes to the server it came from.
    final token = getIt<LessWrongApi>().token;
    if (token != null) await getIt<WebSession>().install(token);
    await _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await _controller.setNavigationDelegate(
      NavigationDelegate(
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
        onWebResourceError: (error) {
          if (mounted && (error.isForMainFrame ?? false)) {
            setState(
              () => _failure = NetworkException(error.description),
            );
          }
        },
        onPageFinished: (_) async {
          final title = await _controller.getTitle();
          if (mounted) setState(() => _title = title ?? '');
        },
        onNavigationRequest: (request) {
          final uri = Uri.tryParse(request.url);
          if (!request.isMainFrame || uri == null || SiteLinks.isSite(uri)) {
            return NavigationDecision.navigate;
          }
          unawaited(openInBrowser(context, uri));
          return NavigationDecision.prevent;
        },
      ),
    );
    await _controller.loadRequest(widget.uri);
  }

  void _retry() {
    setState(() => _failure = null);
    unawaited(_controller.reload());
  }

  Future<void> _goBack() async {
    if (await _controller.canGoBack()) {
      await _controller.goBack();
    } else if (mounted) {
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_goBack());
    },
    child: Scaffold(
      appBar: AppBar(
        leading: CloseButton(onPressed: () => Navigator.pop(context)),
        title: Text(_title, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: context.l10n.openInBrowser,
            icon: const Icon(Icons.open_in_new_rounded),
            onPressed: () async {
              final current = await _controller.currentUrl();
              if (!context.mounted) return;
              await openInBrowser(
                context,
                Uri.tryParse(current ?? '') ?? widget.uri,
              );
            },
          ),
        ],
        bottom: _progress < 100
            ? PreferredSize(
                preferredSize: const Size.fromHeight(2),
                child: LinearProgressIndicator(
                  value: _progress / 100,
                  minHeight: 2,
                ),
              )
            : null,
      ),
      body: _failure != null
          ? AppErrorView(error: _failure!, onRetry: _retry)
          : SafeArea(child: WebViewWidget(controller: _controller)),
    ),
  );
}
