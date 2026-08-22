import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io' show HttpDate;
import 'dart:math';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:lesswrong_app/post/models/models.dart';
import 'package:lesswrong_app/post/repository/post_repository_exception.dart';

/// Reads posts and comments from lesswrong.com.
///
/// LessWrong's public GraphQL gateway answers with a normalised Apollo store:
/// records are hoisted into a `storeDelta` map and referenced from the result
/// tree by `{"$ref": "..."}` pointers. [_resolveRefs] rehydrates that into
/// plain nested JSON before it reaches the models.
///
/// Every failure is translated into a [PostRepositoryException] so callers
/// never have to reason about transport-level errors.
class PostRepository {
  PostRepository({
    http.Client? client,
    int postCacheCapacity = 12,
    Duration retryBackoff = const Duration(milliseconds: 500),
  }) : assert(postCacheCapacity > 0, 'postCacheCapacity must be positive'),
       assert(!retryBackoff.isNegative, 'retryBackoff must not be negative'),
       _client = client ?? http.Client(),
       _postCacheCapacity = postCacheCapacity,
       _retryBackoff = retryBackoff;

  static final Uri _endpoint = Uri.https(
    'www.lesswrong.com',
    '/api/streamGraphql',
  );
  static final Uri _searchEndpoint = Uri.https(
    'www.lesswrong.com',
    '/api/search',
  );
  static final Uri _rssEndpoint = Uri.https(
    'www.lesswrong.com',
    '/feed.xml',
  );

  static const _timeout = Duration(seconds: 20);

  static const _singlePostQuery = r'''
query PostsPageWrapper($documentId: String) {
  post(input: {selector: {documentId: $documentId}}, allowNull: true) {
    result {
      _id
      title
      slug
      url
      postedAt
      baseScore
      voteCount
      commentCount
      contents {
        _id
        html
        plaintextDescription
        wordCount
      }
      user {
        _id
        displayName
        slug
      }
    }
  }
}
''';

  static const _postsQuery = r'''
query multiPostusePostQuery($input: MultiPostInput, $enableTotal: Boolean) {
  posts(input: $input, enableTotal: $enableTotal) {
    results {
      _id
      title
      slug
      url
      postedAt
      baseScore
      voteCount
      commentCount
      contents {
        _id
        plaintextDescription
        wordCount
      }
      user {
        _id
        displayName
        slug
      }
      __typename
    }
    totalCount
    __typename
  }
}
''';

  static const _commentsQuery = r'''
query multiCommentDefaultQuery($input: MultiCommentInput) {
  comments(input: $input) {
    results {
      _id
      postId
      contents {
        _id
        html
        wordCount
      }
      postedAt
      baseScore
      voteCount
      user {
        _id
        displayName
        slug
      }
      parentCommentId
      __typename
    }
    totalCount
    __typename
  }
}
''';

  static const _headers = {
    'Accept': 'application/json',
    'Content-Type': 'application/json; charset=utf-8',
    'Origin': 'https://www.lesswrong.com',
    'Referer': 'https://www.lesswrong.com/',
    'User-Agent':
        'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    'Accept-Language': 'en-US,en;q=0.9',
    'sec-ch-ua':
        '"Chromium";v="126", "Google Chrome";v="126", "Not/A)Brand";v="8"',
    'sec-ch-ua-mobile': '?0',
    'sec-ch-ua-platform': '"Linux"',
    'sec-fetch-mode': 'cors',
    'sec-fetch-site': 'same-origin',
    'sec-fetch-dest': 'empty',
  };

  static const _maxAttempts = 3;
  static const _maxBackoff = Duration(seconds: 10);
  static const _retryableStatuses = {403, 408, 429, 500, 502, 503, 504};

  final http.Client _client;
  final int _postCacheCapacity;
  final Duration _retryBackoff;
  final LinkedHashMap<String, Post> _postCache = LinkedHashMap();
  final Map<String, Future<Post>> _pendingPostRequests = {};
  final Random _random = Random();

  /// Fetches one page of posts for the given feed [view].
  ///
  /// A `null` [view] requests LessWrong's default enriched frontpage.
  ///
  /// When the GraphQL gateway is blocked by bot protection, falls back to
  /// the public RSS feed, which carries fewer fields and only the latest
  /// posts but is served without a challenge.
  Future<PostsPage> fetchPosts({
    required int limit,
    int offset = 0,
    String? view,
  }) async {
    final Map<String, dynamic> body;
    try {
      body = await _postJson(
        _endpoint,
        operationName: 'multiPostusePostQuery',
        payload: [
          {
            'operationName': 'multiPostusePostQuery',
            'variables': {
              'input': {
                'terms': {'limit': limit, 'offset': offset, 'view': ?view},
              },
              'enableTotal': true,
            },
            'query': _postsQuery,
          },
        ],
      );
    } on BlockedException {
      return _fetchPostsFromRss(limit: limit, offset: offset);
    }

    return _parse(body, (envelope) {
      final storeDelta = _storeDelta(envelope);
      final posts = _data(envelope)['posts'] as Map<String, dynamic>;
      final results = posts['results'] as List<dynamic>;
      return PostsPage(
        items: results
            .map((item) => Post.fromJson(_record(item, storeDelta)))
            .toList(),
        totalCount: posts['totalCount'] as int? ?? results.length,
      );
    });
  }

  /// Searches the post index.
  ///
  /// Hits are lightweight: they carry no body, so [fetchPost] is still needed
  /// before a result can be read.
  Future<PostsPage> searchPosts({
    required String query,
    required int limit,
    int page = 0,
  }) async {
    final body = await _postJson(
      _searchEndpoint,
      payload: [
        {
          'indexName': 'posts',
          'params': {'query': query, 'hitsPerPage': limit, 'page': page},
        },
      ],
    );

    return _parse(body, (result) {
      final hits = result['hits'] as List<dynamic>? ?? const [];
      return PostsPage(
        items: hits
            .map((hit) => Post.fromSearchHit(hit as Map<String, dynamic>))
            .toList(),
        totalCount: result['nbHits'] as int? ?? hits.length,
      );
    });
  }

  /// Returns a previously fetched full post and marks it recently used.
  ///
  /// The cache is intentionally process-local and bounded. It makes returning
  /// to a post instant without retaining every long article for the lifetime
  /// of the app.
  Post? cachedPost(String postId) {
    final post = _postCache.remove(postId);
    if (post != null) _postCache[postId] = post;
    return post;
  }

  /// Fetches a single post, including its rendered HTML body.
  ///
  /// Cached posts are returned without another network request. Concurrent
  /// callers for the same uncached post also share one request.
  Future<Post> fetchPost(String postId) {
    final cached = cachedPost(postId);
    if (cached != null) return Future.value(cached);

    final pending = _pendingPostRequests[postId];
    if (pending != null) return pending;

    final request = _fetchPostFromNetwork(postId);
    _pendingPostRequests[postId] = request;
    unawaited(
      request.then<void>(
        (_) => _removePendingRequest(postId, request),
        onError: (Object _, StackTrace _) =>
            _removePendingRequest(postId, request),
      ),
    );
    return request;
  }

  Future<Post> _fetchPostFromNetwork(String postId) async {
    final body = await _postJson(
      _endpoint,
      operationName: 'PostsPageWrapper',
      extraHeaders: {
        'Referer': 'https://www.lesswrong.com/posts/$postId',
        'request-origin-path': '/posts/$postId',
      },
      payload: [
        {
          'operationName': 'PostsPageWrapper',
          'variables': {'documentId': postId},
          'query': _singlePostQuery,
        },
      ],
    );

    final post = _parse(body, (envelope) {
      final storeDelta = _storeDelta(envelope);
      final post = _data(envelope)['post'] as Map<String, dynamic>;
      return Post.fromJson(_record(post['result'], storeDelta));
    });
    _cachePost(post);
    return post;
  }

  /// Fetches one page of comments for [postId], highest scoring first.
  Future<CommentsPage> fetchComments({
    required String postId,
    required int limit,
    int offset = 0,
  }) async {
    final body = await _postJson(
      _endpoint,
      operationName: 'multiCommentDefaultQuery',
      payload: [
        {
          'operationName': 'multiCommentDefaultQuery',
          'variables': {
            'input': {
              'terms': {
                'view': 'postCommentsTop',
                'postId': postId,
                'limit': limit,
                'offset': offset,
              },
              'enableTotal': true,
            },
          },
          'query': _commentsQuery,
        },
      ],
    );

    return _parse(body, (envelope) {
      final storeDelta = _storeDelta(envelope);
      final comments = _data(envelope)['comments'] as Map<String, dynamic>;
      final results = comments['results'] as List<dynamic>;
      return CommentsPage(
        items: results
            .map((item) => Comment.fromJson(_record(item, storeDelta)))
            .toList(),
        totalCount: comments['totalCount'] as int? ?? results.length,
      );
    });
  }

  /// Releases the underlying HTTP connection pool and cached post bodies.
  void close() {
    _postCache.clear();
    _pendingPostRequests.clear();
    _client.close();
  }

  // ------------------------------------------------------------ rss fallback

  /// Serves the frontpage from the public RSS feed when the GraphQL gateway
  /// is blocked. The feed only carries the latest posts and no scores, so
  /// pages past its length come back empty.
  Future<PostsPage> _fetchPostsFromRss({
    required int limit,
    required int offset,
  }) async {
    final http.Response response;
    try {
      response = await _client
          .get(_rssEndpoint, headers: _headers)
          .timeout(_timeout);
    } on Exception catch (error, stackTrace) {
      throw NetworkException(error, stackTrace);
    }
    if (response.statusCode != 200) {
      throw ServerException(
        response.statusCode,
        'HTTP ${response.statusCode}',
        StackTrace.current,
      );
    }

    return _parse(
      html_parser.parse(response.body),
      (document) {
        final items = document.getElementsByTagName('item').toList();
        final page = items
            .skip(offset)
            .take(limit)
            .map(_postFromRssItem)
            .whereType<Post>()
            .toList();
        return PostsPage(items: page, totalCount: items.length);
      },
    );
  }

  Post? _postFromRssItem(dom.Element item) {
    String text(String tag) {
      final elements = item.getElementsByTagName(tag);
      return elements.isEmpty ? '' : elements.first.text.trim();
    }

    final link = text('link');
    final match = RegExp(r'/posts/([^/?#]+)').firstMatch(link);
    if (match == null) return null;
    return Post(
      id: match.group(1)!,
      slug: Uri.tryParse(link)?.pathSegments.last ?? '',
      title: text('title'),
      url: link,
      postedAt: _parseRssDate(text('pubDate')),
      authorName: text('dc:creator'),
      htmlContent: text('description'),
    );
  }

  DateTime? _parseRssDate(String value) {
    if (value.isEmpty) return null;
    try {
      return HttpDate.parse(value);
    } on FormatException {
      return DateTime.tryParse(value);
    }
  }

  void _cachePost(Post post) {
    _postCache.remove(post.id);
    _postCache[post.id] = post;
    while (_postCache.length > _postCacheCapacity) {
      _postCache.remove(_postCache.keys.first);
    }
  }

  void _removePendingRequest(String postId, Future<Post> request) {
    _pendingPostRequests.removeWhere(
      (id, pending) => id == postId && identical(pending, request),
    );
  }

  // ------------------------------------------------------------- transport

  /// Posts [payload] and returns the first element of the JSON array the API
  /// answers with, translating every failure into a typed exception.
  Future<Map<String, dynamic>> _postJson(
    Uri uri, {
    required List<Object?> payload,
    String? operationName,
    Map<String, String> extraHeaders = const {},
  }) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              ..._headers,
              'x-apollo-operation-name': ?operationName,
              ...extraHeaders,
            },
            body: jsonEncode(payload),
          )
          .timeout(_timeout);
    } on Exception catch (error, stackTrace) {
      throw NetworkException(error, stackTrace);
    }

    if (response.statusCode == 403 || response.statusCode == 429) {
      // Vercel's bot protection answered with a challenge/block page.
      throw BlockedException(
        response.statusCode,
        'HTTP ${response.statusCode}',
        StackTrace.current,
      );
    }
    if (response.statusCode != 200) {
      throw ServerException(
        response.statusCode,
        'HTTP ${response.statusCode}',
        StackTrace.current,
      );
    }

    try {
      final decoded = jsonDecode(response.body) as List<dynamic>;
      return decoded.first as Map<String, dynamic>;
    } on Object catch (error, stackTrace) {
      throw MalformedResponseException(error, stackTrace);
    }
  }

  // --------------------------------------------------------------- parsing

  /// Runs [parser] over an already decoded input, converting any shape
  /// mismatch into a [MalformedResponseException].
  T _parse<I, T>(
    I input,
    T Function(I input) parser,
  ) {
    try {
      return parser(input);
    } on Object catch (error, stackTrace) {
      throw MalformedResponseException(error, stackTrace);
    }
  }

  Map<String, dynamic> _storeDelta(Map<String, dynamic> envelope) =>
      envelope['storeDelta'] as Map<String, dynamic>? ?? const {};

  Map<String, dynamic> _data(Map<String, dynamic> envelope) =>
      (envelope['result'] as Map<String, dynamic>)['data']
          as Map<String, dynamic>;

  /// Turns a value that may be a `$ref` pointer into a fully resolved record.
  Map<String, dynamic> _record(
    Object? value,
    Map<String, dynamic> storeDelta,
  ) {
    var record = value! as Map<String, dynamic>;
    final ref = record[r'$ref'];
    if (ref is String) {
      record = storeDelta[ref] as Map<String, dynamic>? ?? record;
    }
    return _resolveRefs(record, storeDelta);
  }

  /// Recursively replaces `{"$ref": id}` pointers with the record they name.
  Map<String, dynamic> _resolveRefs(
    Map<String, dynamic> object,
    Map<String, dynamic> storeDelta,
  ) {
    final resolved = <String, dynamic>{};
    for (final entry in object.entries) {
      resolved[entry.key] = _resolveValue(entry.value, storeDelta);
    }
    return resolved;
  }

  Object? _resolveValue(Object? value, Map<String, dynamic> storeDelta) {
    if (value is List) {
      return value.map((item) => _resolveValue(item, storeDelta)).toList();
    }
    if (value is! Map<String, dynamic>) {
      return value;
    }
    final ref = value[r'$ref'];
    if (ref is String) {
      final target = storeDelta[ref];
      return target is Map<String, dynamic>
          ? _resolveRefs(target, storeDelta)
          : value;
    }
    return _resolveRefs(value, storeDelta);
  }
}
