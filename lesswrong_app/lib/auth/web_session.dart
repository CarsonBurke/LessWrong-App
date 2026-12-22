import 'package:lesswrong_app/api/api_config.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Shares a session with the pages of the site shown inside the app.
///
/// The site keeps its session token in a cookie. Handing it over lets the few
/// things only the site can do work without signing in twice, and reading it
/// back is how signing in on the site's own page reaches the app.
class WebSession {
  const WebSession();

  static const _cookieName = 'loginToken';

  WebViewCookieManager get _cookies => WebViewCookieManager();

  Future<String?> readToken() async {
    final cookies = await _cookies.getCookies(domain: ApiConfig.baseUri);
    for (final cookie in cookies) {
      if (cookie.name == _cookieName && cookie.value.isNotEmpty) {
        return cookie.value;
      }
    }
    return null;
  }

  Future<void> install(String token) => _cookies.setCookie(
    WebViewCookie(
      name: _cookieName,
      value: token,
      domain: ApiConfig.baseUri.host,
    ),
  );

  Future<void> clear() => _cookies.clearCookies();
}
