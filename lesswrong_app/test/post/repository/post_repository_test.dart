import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';
import 'package:lesswrong_app/post/repository/post_repository_exception.dart';

/// A GraphQL envelope in the normalised shape the API actually returns:
/// results are `$ref` pointers into `storeDelta`.
String postsEnvelope() => jsonEncode([
  {
    'result': {
      'data': {
        'posts': {
          'results': [
            {r'$ref': 'Post:1'},
            {r'$ref': 'Post:2'},
          ],
          'totalCount': 10,
        },
      },
    },
    'storeDelta': {
      'Post:1': {
        '_id': '1',
        'title': 'First',
        'slug': 'first',
        'baseScore': 30,
        'commentCount': 2,
        'user': {r'$ref': 'User:1'},
        'contents': {r'$ref': 'Contents:1'},
      },
      'Post:2': {
        '_id': '2',
        'title': 'Second',
        'user': {r'$ref': 'User:1'},
      },
      'User:1': {'_id': 'u1', 'displayName': 'Author'},
      'Contents:1': {'wordCount': 250, 'plaintextDescription': 'Hi'},
    },
  },
]);

void main() {
  group('PostRepository', () {
    late http.Request captured;

    PostRepository repositoryReturning(
      String body, {
      int statusCode = 200,
    }) {
      return PostRepository(
        client: MockClient((request) async {
          captured = request;
          return http.Response(
            body,
            statusCode,
            headers: {
              'content-type': 'application/json; charset=utf-8',
            },
          );
        }),
      );
    }

    group('fetchPosts', () {
      test(r'resolves $ref pointers into nested records', () async {
        final page = await repositoryReturning(postsEnvelope()).fetchPosts(
          limit: 2,
        );

        expect(page.totalCount, 10);
        expect(page.items, hasLength(2));
        expect(page.items.first.title, 'First');
        expect(page.items.first.authorName, 'Author');
        expect(page.items.first.wordCount, 250);
        expect(page.hasMore, isTrue);
      });

      test('sends limit, offset and view as GraphQL terms', () async {
        await repositoryReturning(postsEnvelope()).fetchPosts(
          limit: 20,
          offset: 40,
          view: 'curated',
        );

        final body = jsonDecode(captured.body) as List<dynamic>;
        final variables =
            (body.first as Map<String, dynamic>)['variables']
                as Map<String, dynamic>;
        final terms =
            (variables['input'] as Map<String, dynamic>)['terms']
                as Map<String, dynamic>;

        expect(terms['limit'], 20);
        expect(terms['offset'], 40);
        expect(terms['view'], 'curated');
      });

      test('omits the view term for the default feed', () async {
        await repositoryReturning(postsEnvelope()).fetchPosts(limit: 20);

        final body = jsonDecode(captured.body) as List<dynamic>;
        final variables =
            (body.first as Map<String, dynamic>)['variables']
                as Map<String, dynamic>;
        final terms =
            (variables['input'] as Map<String, dynamic>)['terms']
                as Map<String, dynamic>;

        expect(terms.containsKey('view'), isFalse);
      });
    });

    group('fetchPost', () {
      String singlePostEnvelope(String id) => jsonEncode([
        {
          'result': {
            'data': {
              'post': {
                'result': {r'$ref': 'Post:$id'},
              },
            },
          },
          'storeDelta': {
            'Post:$id': {
              '_id': id,
              'title': 'Post $id',
              'contents': {r'$ref': 'Contents:$id'},
            },
            'Contents:$id': {'html': '<p>Body $id</p>', 'wordCount': 100},
          },
        },
      ]);

      test(r'resolves the single post behind its $ref', () async {
        final body = jsonEncode([
          {
            'result': {
              'data': {
                'post': {
                  'result': {r'$ref': 'Post:1'},
                },
              },
            },
            'storeDelta': {
              'Post:1': {
                '_id': '1',
                'title': 'The post',
                'contents': {r'$ref': 'Contents:1'},
              },
              'Contents:1': {'html': '<p>Body</p>', 'wordCount': 100},
            },
          },
        ]);

        final post = await repositoryReturning(body).fetchPost('1');

        expect(post.title, 'The post');
        expect(post.htmlContent, '<p>Body</p>');
        expect(post.wordCount, 100);
      });

      test('reuses a cached full post without another request', () async {
        var requestCount = 0;
        final repository = PostRepository(
          client: MockClient((_) async {
            requestCount++;
            return http.Response(singlePostEnvelope('1'), 200);
          }),
        );

        final first = await repository.fetchPost('1');
        final second = await repository.fetchPost('1');

        expect(second, same(first));
        expect(repository.cachedPost('1'), same(first));
        expect(requestCount, 1);
      });

      test('evicts the least recently used full post', () async {
        var requestCount = 0;
        final repository = PostRepository(
          postCacheCapacity: 1,
          client: MockClient((request) async {
            requestCount++;
            final body = jsonDecode(request.body) as List<dynamic>;
            final variables =
                (body.first as Map<String, dynamic>)['variables']
                    as Map<String, dynamic>;
            final id = variables['documentId'] as String;
            return http.Response(singlePostEnvelope(id), 200);
          }),
        );

        await repository.fetchPost('1');
        await repository.fetchPost('2');
        await repository.fetchPost('1');

        expect(requestCount, 3);
        expect(repository.cachedPost('2'), isNull);
      });
    });

    group('fetchComments', () {
      test('parses comments and the total count', () async {
        final body = jsonEncode([
          {
            'result': {
              'data': {
                'comments': {
                  'results': [
                    {r'$ref': 'Comment:1'},
                  ],
                  'totalCount': 3,
                },
              },
            },
            'storeDelta': {
              'Comment:1': {
                '_id': 'c1',
                'postId': 'p1',
                'baseScore': 5,
                'parentCommentId': null,
                'contents': {'html': '<p>Nice</p>'},
                'user': {'displayName': 'Commenter'},
              },
            },
          },
        ]);

        final page = await repositoryReturning(body).fetchComments(
          postId: 'p1',
          limit: 25,
        );

        expect(page.totalCount, 3);
        expect(page.items.single.htmlContent, '<p>Nice</p>');
        expect(page.items.single.authorName, 'Commenter');
        expect(page.hasMore, isTrue);
      });
    });

    group('searchPosts', () {
      test('maps search hits onto posts', () async {
        final body = jsonEncode([
          {
            'hits': [
              {
                'objectID': 's1',
                'title': 'Hit',
                'authorDisplayName': 'Searcher',
                'baseScore': 4,
              },
            ],
            'nbHits': 1,
          },
        ]);

        final page = await repositoryReturning(body).searchPosts(
          query: 'alignment',
          limit: 20,
        );

        expect(page.items.single.id, 's1');
        expect(page.items.single.title, 'Hit');
        expect(page.hasMore, isFalse);
      });
    });

    group('failure mapping', () {
      test('turns a transport failure into a NetworkException', () async {
        final repository = PostRepository(
          client: MockClient(
            (_) async => throw http.ClientException('offline'),
          ),
        );

        await expectLater(
          repository.fetchPosts(limit: 1),
          throwsA(isA<NetworkException>()),
        );
      });

      test('turns a timeout into a NetworkException', () async {
        final repository = PostRepository(
          client: MockClient(
            (_) async => throw TimeoutException('too slow'),
          ),
        );

        await expectLater(
          repository.fetchPosts(limit: 1),
          throwsA(isA<NetworkException>()),
        );
      });

      test('turns a non-200 response into a ServerException', () async {
        await expectLater(
          repositoryReturning('nope', statusCode: 503).fetchPosts(limit: 1),
          throwsA(
            isA<ServerException>().having(
              (e) => e.statusCode,
              'statusCode',
              503,
            ),
          ),
        );
      });

      test(
        'turns unparseable JSON into a MalformedResponseException',
        () async {
          await expectLater(
            repositoryReturning('<html>oops</html>').fetchPosts(limit: 1),
            throwsA(isA<MalformedResponseException>()),
          );
        },
      );

      test(
        'turns an unexpected shape into a MalformedResponseException',
        () async {
          await expectLater(
            repositoryReturning(
              jsonEncode([
                {'result': <String, dynamic>{}},
              ]),
            ).fetchPosts(limit: 1),
            throwsA(isA<MalformedResponseException>()),
          );
        },
      );
    });

    test('close releases the underlying client', () {
      var closed = false;
      PostRepository(client: _ClosableMockClient(() => closed = true)).close();
      expect(closed, isTrue);
    });
  });

  group('PostRepositoryException', () {
    test('compares by kind and message, not by stack trace', () {
      final first = NetworkException('boom', StackTrace.current);
      final second = NetworkException('boom', StackTrace.current);
      expect(first, second);
      expect(
        first,
        isNot(MalformedResponseException('boom', StackTrace.current)),
      );
    });

    test('includes the status code in a ServerException description', () {
      expect(
        ServerException(500, 'HTTP 500', StackTrace.current).toString(),
        'ServerException(500)',
      );
    });
  });
}

class _ClosableMockClient extends http.BaseClient {
  _ClosableMockClient(this.onClose);

  final void Function() onClose;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    throw UnimplementedError();
  }

  @override
  void close() => onClose();
}
