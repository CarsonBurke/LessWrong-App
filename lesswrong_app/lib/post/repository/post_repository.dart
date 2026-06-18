import 'dart:convert';

import 'package:http/http.dart' as http;

class LessWrongPost {
  const LessWrongPost({
    required this.id,
    required this.title,
    required this.url,
    required this.postedAt,
    required this.baseScore,
    required this.voteCount,
    required this.commentCount,
    required this.wordCount,
    required this.authorName,
    required this.htmlContent,
    required this.plaintextDescription,
  });

  factory LessWrongPost.fromJson(Map<String, dynamic> json) {
    final contents = json['contents'] as Map<String, dynamic>?;
    final user = json['user'] as Map<String, dynamic>?;
    return LessWrongPost(
      id: json['_id'] as String,
      title: json['title'] as String? ?? '',
      url: json['url'] as String? ?? '',
      postedAt: json['postedAt'] as String? ?? '',
      baseScore: json['baseScore'] as int? ?? 0,
      voteCount: json['voteCount'] as int? ?? 0,
      commentCount: json['commentCount'] as int? ?? 0,
      wordCount: contents?['wordCount'] as int? ?? 0,
      authorName: user?['displayName'] as String? ?? 'Unknown',
      htmlContent: contents?['html'] as String? ?? '',
      plaintextDescription:
          contents?['plaintextDescription'] as String? ?? '',
    );
  }

  final String id;
  final String title;
  final String url;
  final String postedAt;
  final int baseScore;
  final int voteCount;
  final int commentCount;
  final int wordCount;
  final String authorName;
  final String htmlContent;
  final String plaintextDescription;
}

class LessWrongComment {
  const LessWrongComment({
    required this.id,
    required this.postId,
    required this.htmlContent,
    required this.authorName,
    required this.baseScore,
    required this.voteCount,
    required this.postedAt,
    required this.parentCommentId,
  });

  factory LessWrongComment.fromJson(Map<String, dynamic> json) {
    final contents = json['contents'] as Map<String, dynamic>?;
    final user = json['user'] as Map<String, dynamic>?;
    return LessWrongComment(
      id: json['_id'] as String,
      postId: json['postId'] as String? ?? '',
      htmlContent: contents?['html'] as String? ?? '',
      authorName: user?['displayName'] as String? ?? 'Unknown',
      baseScore: json['baseScore'] as int? ?? 0,
      voteCount: json['voteCount'] as int? ?? 0,
      postedAt: json['postedAt'] as String? ?? '',
      parentCommentId: json['parentCommentId'] as String?,
    );
  }

  final String id;
  final String postId;
  final String htmlContent;
  final String authorName;
  final int baseScore;
  final int voteCount;
  final String postedAt;
  final String? parentCommentId;

  bool get isTopLevel => parentCommentId == null;
}

class PostsPage {
  const PostsPage({required this.posts, required this.totalCount});

  final List<LessWrongPost> posts;
  final int totalCount;

  bool get hasMore => posts.length < totalCount;
}

class CommentsPage {
  const CommentsPage({required this.comments, required this.totalCount});

  final List<LessWrongComment> comments;
  final int totalCount;

  bool get hasMore => comments.length < totalCount;
}

class PostRepository {
  PostRepository({http.Client? client}) : _client = client ?? http.Client();

  static const _endpoint = 'https://www.lesswrong.com/api/streamGraphql';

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
  };

  final http.Client _client;

  Map<String, dynamic> _resolveRefs(
    Map<String, dynamic> obj,
    Map<String, dynamic> storeDelta,
  ) {
    final resolved = <String, dynamic>{};
    for (final entry in obj.entries) {
      final value = entry.value;
      if (value is Map<String, dynamic> && value.containsKey(r'$ref')) {
        final ref = value[r'$ref'] as String;
        final refData = storeDelta[ref];
        if (refData is Map<String, dynamic>) {
          resolved[entry.key] = _resolveRefs(refData, storeDelta);
        } else {
          resolved[entry.key] = value;
        }
      } else if (value is Map<String, dynamic>) {
        resolved[entry.key] = _resolveRefs(value, storeDelta);
      } else if (value is List) {
        resolved[entry.key] = value.map((item) {
          if (item is Map<String, dynamic>) {
            if (item.containsKey(r'$ref')) {
              final ref = item[r'$ref'] as String;
              final refData = storeDelta[ref];
              if (refData is Map<String, dynamic>) {
                return _resolveRefs(refData, storeDelta);
              }
              return item;
            }
            return _resolveRefs(item, storeDelta);
          }
          return item;
        }).toList();
      } else {
        resolved[entry.key] = value;
      }
    }
    return resolved;
  }

  List<dynamic> _parseResponse(http.Response response) {
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}');
    }
    return jsonDecode(response.body) as List<dynamic>;
  }

  Future<PostsPage> fetchPosts({
    required int limit,
    int offset = 0,
    String? searchQuery,
    String? view,
  }) async {
    final terms = <String, dynamic>{
      'limit': limit,
      'offset': offset,
    };
    if (searchQuery != null && searchQuery.isNotEmpty) {
      terms['query'] = searchQuery;
    }
    if (view != null) {
      terms['view'] = view;
    }

    final payload = jsonEncode([
      {
        'operationName': 'multiPostusePostQuery',
        'variables': {
          'input': {'terms': terms},
          'enableTotal': true,
        },
        'query': _postsQuery,
      },
    ]);

    final response = await _client.post(
      Uri.parse(_endpoint),
      headers: {
        ..._headers,
        'x-apollo-operation-name': 'multiPostusePostQuery',
      },
      body: payload,
    );

    final body = _parseResponse(response);
    final envelope = body[0] as Map<String, dynamic>;
    final storeDelta =
        envelope['storeDelta'] as Map<String, dynamic>? ?? {};

    final resultData = (envelope['result'] as Map<String, dynamic>)['data']
        as Map<String, dynamic>;
    final postsData = resultData['posts'] as Map<String, dynamic>;
    final totalCount = postsData['totalCount'] as int? ?? 0;
    final results = postsData['results'] as List<dynamic>;

    final posts = results.map((item) {
      var postMap = item as Map<String, dynamic>;
      if (postMap.containsKey(r'$ref')) {
        final ref = postMap[r'$ref'] as String;
        postMap = storeDelta[ref] as Map<String, dynamic>? ?? postMap;
      }
      final resolved = _resolveRefs(postMap, storeDelta);
      return LessWrongPost.fromJson(resolved);
    }).toList();

    return PostsPage(posts: posts, totalCount: totalCount);
  }

  Future<LessWrongPost> fetchPost(String postId) async {
    final payload = jsonEncode([
      {
        'operationName': 'PostsPageWrapper',
        'variables': {'documentId': postId},
        'query': _singlePostQuery,
      },
    ]);

    final response = await _client.post(
      Uri.parse(_endpoint),
      headers: {
        ..._headers,
        'Referer': 'https://www.lesswrong.com/posts/$postId',
        'request-origin-path': '/posts/$postId',
        'x-apollo-operation-name': 'PostsPageWrapper',
      },
      body: payload,
    );

    final body = _parseResponse(response);
    final envelope = body[0] as Map<String, dynamic>;
    final storeDelta =
        envelope['storeDelta'] as Map<String, dynamic>? ?? {};

    final resultData = (envelope['result'] as Map<String, dynamic>)['data']
        as Map<String, dynamic>;
    final postResult = (resultData['post'] as Map<String, dynamic>)['result']
        as Map<String, dynamic>;
    final ref = postResult[r'$ref'] as String;

    final postData = storeDelta[ref] as Map<String, dynamic>? ?? {};
    final resolved = _resolveRefs(postData, storeDelta);

    return LessWrongPost.fromJson(resolved);
  }

  Future<CommentsPage> fetchComments({
    required String postId,
    required int limit,
    int offset = 0,
  }) async {
    final payload = jsonEncode([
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
    ]);

    final response = await _client.post(
      Uri.parse(_endpoint),
      headers: {
        ..._headers,
        'x-apollo-operation-name': 'multiCommentDefaultQuery',
      },
      body: payload,
    );

    final body = _parseResponse(response);
    final envelope = body[0] as Map<String, dynamic>;
    final storeDelta =
        envelope['storeDelta'] as Map<String, dynamic>? ?? {};

    final resultData = (envelope['result'] as Map<String, dynamic>)['data']
        as Map<String, dynamic>;
    final commentsData = resultData['comments'] as Map<String, dynamic>;
    final totalCount = commentsData['totalCount'] as int? ?? 0;
    final results = commentsData['results'] as List<dynamic>;

    final comments = results.map((item) {
      var commentMap = item as Map<String, dynamic>;
      if (commentMap.containsKey(r'$ref')) {
        final ref = commentMap[r'$ref'] as String;
        commentMap =
            storeDelta[ref] as Map<String, dynamic>? ?? commentMap;
      }
      final resolved = _resolveRefs(commentMap, storeDelta);
      return LessWrongComment.fromJson(resolved);
    }).toList();

    return CommentsPage(comments: comments, totalCount: totalCount);
  }
}
