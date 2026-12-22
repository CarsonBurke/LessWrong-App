/// Where the app talks to.
///
/// Defaults to production. Point a debug build at a local ForumMagnum with
/// `--dart-define=LW_BASE_URL=http://10.0.2.2:3456`; see `tool/dev_backend/`.
abstract final class ApiConfig {
  static const baseUrl = String.fromEnvironment(
    'LW_BASE_URL',
    defaultValue: 'https://www.lesswrong.com',
  );

  static final Uri baseUri = Uri.parse(baseUrl);
  static final Uri graphql = baseUri.resolve('/graphql');
  static final Uri search = baseUri.resolve('/api/search');

  /// Where the site's editor sends pictures. The preset is not a secret: it is
  /// in the page of anyone who writes there.
  static final Uri imageUpload = Uri.parse(
    const String.fromEnvironment(
      'LW_IMAGE_UPLOAD_URL',
      defaultValue: 'https://api.cloudinary.com/v1_1/lesswrong-2-0/auto/upload',
    ),
  );
  static const imageUploadPreset = 'lexical_client_upload';

  /// Identifies the client truthfully. The public API is served to any client;
  /// there is no need to impersonate a browser.
  static const userAgent = 'LessWrongMobile/2.0';

  /// Hosts whose links open inside the app.
  static const siteHosts = {
    'www.lesswrong.com',
    'lesswrong.com',
    'www.lesserwrong.com',
    'www.alignmentforum.org',
    'alignmentforum.org',
  };

  /// The full address of something [url] refers to in content, never in the
  /// clear. Every host in use has long since moved to TLS.
  static String mediaUrl(String url) {
    if (url.startsWith('//')) return 'https:$url';
    if (url.startsWith('/')) return 'https://www.lesswrong.com$url';
    return url.replaceFirst(_cleartext, 'https://');
  }

  static final _cleartext = RegExp('^http://', caseSensitive: false);

  /// The canonical web address of an in-app [location].
  static Uri webUrl(String location) => baseUri.resolve(location);
}
