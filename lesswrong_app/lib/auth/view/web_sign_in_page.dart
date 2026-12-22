import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/cubit/auth_cubit.dart';
import 'package:lesswrong_app/auth/web_session.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// The site's own sign-in page, for signing in with GitHub or creating an
/// account. Pops `true` once there is a session.
class WebSignInPage extends StatefulWidget {
  const WebSignInPage({super.key});

  @override
  State<WebSignInPage> createState() => _WebSignInPageState();
}

class _WebSignInPageState extends State<WebSignInPage> {
  final WebSession _session = getIt<WebSession>();
  late final WebViewController _controller = WebViewController();
  int _progress = 0;
  bool _isAdopting = false;
  ApiException? _failure;

  /// Whose page it is. Signing in with GitHub, say, leaves the site.
  String _host = ApiConfig.baseUri.host;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  @override
  void dispose() {
    // The app has the session now. Other web views, such as embeds, would
    // share it.
    unawaited(_session.clear());
    super.dispose();
  }

  Future<void> _start() async {
    // A session left over from before would be mistaken for a new one.
    await _session.clear();
    await _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    await _controller.setNavigationDelegate(
      NavigationDelegate(
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
        onPageFinished: (_) => _checkSession(),
        onWebResourceError: (error) {
          if (mounted && (error.isForMainFrame ?? false)) {
            setState(
              () => _failure = NetworkException(error.description),
            );
          }
        },
        // The site signs in with a password without loading another page.
        onUrlChange: (change) {
          final host = Uri.tryParse(change.url ?? '')?.host;
          if (mounted && host != null) setState(() => _host = host);
          unawaited(_checkSession());
        },
      ),
    );
    await _controller.loadRequest(ApiConfig.baseUri.resolve('/login'));
  }

  void _retry() {
    setState(() => _failure = null);
    unawaited(_controller.reload());
  }

  Future<void> _checkSession() async {
    if (_isAdopting) return;
    final token = await _session.readToken();
    if (token == null || !mounted || _isAdopting) return;
    setState(() => _isAdopting = true);
    try {
      await context.read<AuthCubit>().signInWithToken(token);
      if (mounted) Navigator.pop(context, true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _isAdopting = false);
      if (error is ApiException) {
        context.showFailure(error);
      } else {
        // The device would not keep the session.
        context.showMessage(context.l10n.errorUnknown);
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.signIn),
          Text(_host, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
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
    body: _isAdopting
        ? const Center(child: BrandedProgressIndicator())
        : _failure != null
        ? AppErrorView(error: _failure!, onRetry: _retry)
        : SafeArea(child: WebViewWidget(controller: _controller)),
  );
}
