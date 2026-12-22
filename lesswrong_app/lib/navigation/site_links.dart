import 'package:lesswrong_app/api/api_config.dart';
import 'package:lesswrong_app/models/models.dart';

/// Maps addresses on lesswrong.com to pages in the app.
///
/// The app's own locations are the site's paths wherever there is a match, so
/// links, deep links and sharing all speak one language.
abstract final class SiteLinks {
  /// The in-app location for [uri], or `null` if this belongs in a browser.
  static String? resolve(Uri uri) {
    if (uri.hasScheme && uri.scheme != 'http' && uri.scheme != 'https') {
      return null;
    }
    if (uri.host.isNotEmpty &&
        !ApiConfig.siteHosts.contains(uri.host) &&
        uri.host != ApiConfig.baseUri.host) {
      return null;
    }

    final List<String> path;
    final Map<String, String> parameters;
    try {
      path = uri.pathSegments.where((part) => part.isNotEmpty).toList();
      parameters = uri.queryParameters;
    } on FormatException {
      // Escapes that do not spell anything.
      return null;
    }
    if (path.isEmpty) return '/home';
    final fragment = uri.fragment;
    // Older links put the comment in the fragment.
    final isComment =
        _documentId.hasMatch(fragment) && !_word.hasMatch(fragment);
    final commentId = parameters['commentId'] ?? (isComment ? fragment : null);
    final section = isComment || fragment.isEmpty ? null : fragment;

    String post(List<String> segments) =>
        _location(segments, commentId: commentId, section: section);
    String topic(String slug) => commentId == null
        ? _location(['w', slug], lens: parameters['lens'] ?? parameters['l'])
        : _location(['w', slug, 'discussion'], commentId: commentId);

    return switch (path) {
      ['posts', final id, 'comment', final comment] => _location([
        'posts',
        id,
      ], commentId: comment),
      ['posts', final id, final slug, 'comment', final comment] => _location([
        'posts',
        id,
        slug,
      ], commentId: comment),
      ['posts', final id] => post(['posts', id]),
      ['posts', final id, final slug, ...] => post(['posts', id, slug]),
      ['events', final id, ...] when _documentId.hasMatch(id) => post([
        'posts',
        id,
      ]),
      ['g', _, 'p', final id, ...] => post(['posts', id]),
      ['s', final sequence, 'p', final id, ...] => post([
        's',
        sequence,
        'p',
        id,
      ]),
      ['s' || 'sequences', final id, ...] => _location(['s', id]),
      ['users', final slug, ...] => _location(['users', slug]),
      ['w' || 'tag' || 'p', final slug, 'discussion'] => _location([
        'w',
        slug,
        'discussion',
      ], commentId: commentId),
      ['w' || 'tag' || 'p', final slug, ...] => topic(slug),
      ['groups', final id, ...] when _documentId.hasMatch(id) => _location([
        'groups',
        id,
      ]),
      ['inbox', final id] when _documentId.hasMatch(id) => _location([
        'inbox',
        id,
      ]),

      // Addresses from before the site moved to its present software, which
      // old posts are full of.
      ['lw', final id, ...] || ['r', _, 'lw', final id, ...] => _location([
        'posts',
        'legacy',
        id,
      ]),

      ['rationality' || 'codex' || 'hpmor' || 'highlights'] =>
        '/collections/${path[0]}',
      ['sequences'] => '/collections/rationality',
      ['reviewVoting' || 'quickReview', final year]
          when _reviewYear(year) != null =>
        AnnualReview(_reviewYear(year)!).location,
      ['reviewVoting' || 'quickReview'] => '/review',
      ['bestoflesswrong' || 'leastwrong'] => '/best',
      // Chapters of the site's books are addressed by their post's slug.
      ['rationality' || 'codex' || 'hpmor' || 'highlights', final slug] =>
        _location(['posts', 'by-slug', slug]),
      ['library'] => '/explore',

      ['search'] => Uri(
        path: '/search',
        queryParameters: {'query': ?parameters['query']},
      ).toString(),
      ['quicktakes' || 'shortform' || 'recentdiscussion'] => '/discuss',
      ['allPosts' || 'allposts'] => '/archive',
      ['concepts' || 'wikitags' || 'tags', ...] => '/topics',
      ['community', ...] || ['events'] => '/events',
      ['inbox'] when parameters['conversation'] != null => _location([
        'inbox',
        parameters['conversation']!,
      ]),
      ['notifications'] || ['inbox'] => '/inbox',
      ['bookmarks'] => '/bookmarks',
      ['drafts'] => '/drafts',
      ['account'] => '/settings',
      ['manageSubscriptions'] => '/settings/subscriptions',
      ['questions'] => '/questions',
      ['newPost'] => '/compose/post',
      ['login'] || ['auth', ...] => '/sign-in',
      ['editPost'] when parameters['postId'] != null => Uri(
        path: '/compose/post',
        queryParameters: {'id': parameters['postId']},
      ).toString(),
      _ => null,
    };
  }

  /// Escapes what came out of a link, so that it stays the one part of the
  /// location it is meant to be.
  static String _location(
    List<String> segments, {
    String? commentId,
    String? lens,
    String? section,
  }) => Uri(
    pathSegments: ['', ...segments],
    queryParameters: commentId == null && lens == null
        ? null
        : {'commentId': ?commentId, 'lens': ?lens},
    fragment: section,
  ).toString();

  /// Whether [uri] is a page of the site, or of the server in its place.
  static bool isSite(Uri uri) =>
      (uri.scheme == 'https' || uri.scheme == ApiConfig.baseUri.scheme) &&
      (uri.host == ApiConfig.baseUri.host ||
          ApiConfig.siteHosts.contains(uri.host));

  static int? _reviewYear(String text) {
    final year = int.tryParse(text);
    return year == null || year < AnnualReview.firstYear || year > 2100
        ? null
        : year;
  }

  /// Ids are 17 characters without the easily confused ones, or longer for
  /// documents that were migrated.
  static final _documentId = RegExp(r'^[0-9A-Za-z]{17,24}$');

  /// A long word, as in a heading, looks like an id but for its letters.
  static final _word = RegExp(r'^[A-Z]?[a-z]+$');
}
