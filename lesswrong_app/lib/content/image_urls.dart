/// Asks LessWrong's image host for a rendition no wider than [pixelWidth].
///
/// Authors upload multi-megabyte screenshots; at phone size they are a few
/// dozen kilobytes. Other hosts' images are returned unchanged.
String sizedImageUrl(String url, int pixelWidth) {
  final match = _cloudinary.firstMatch(url);
  if (match == null) return url;
  // Animations would be flattened to their first frame by some formats.
  if (url.toLowerCase().endsWith('.gif')) return url;
  // Few distinct sizes, so that they are likely to be cached already.
  final width = _widths.firstWhere(
    (width) => width >= pixelWidth,
    orElse: () => _widths.last,
  );
  return '${match[1]}f_auto,q_auto,c_limit,w_$width/${match[2]}';
}

const _widths = [160, 320, 640, 1080, 1440, 2048];

/// Captures the address up to `/upload/` and the image's own path, dropping an
/// automatic-format transformation in between but leaving any other alone.
final _cloudinary = RegExp(
  r'^(https?://res\.cloudinary\.com/[^/]+/image/upload/)'
  '(?:f_auto,q_auto/|q_auto,f_auto/|f_auto/|q_auto/)?'
  r'((?:v\d+/|(?![a-z]+_)).+)$',
);
