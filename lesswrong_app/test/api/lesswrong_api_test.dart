import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/storage/storage.dart';

import '../support/test_database.dart';

void main() {
  late List<http.Request> requests;
  late FutureOr<http.Response> Function(int attempt) respond;
  late LessWrongApi api;

  http.Response json(Object? body, {int status = 200}) => http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json'},
  );

  setUp(() {
    requests = [];
    api = LessWrongApi(
      client: MockClient((request) async {
        requests.add(request);
        return respond(requests.length);
      }),
    );
  });

  test('sends the content type the server insists on', () async {
    respond = (_) => json({
      'data': {'a': 1},
    });
    await api.query('{ a }');
    expect(requests.single.headers['content-type'], 'application/json');
  });

  test('the session does not follow a redirect elsewhere', () async {
    respond = (_) => http.Response(
      '',
      303,
      headers: {'location': 'https://elsewhere.example/'},
    );
    api.token = 'token';
    await expectLater(api.query('{ a }'), throwsA(isA<ServerException>()));
    expect(requests.every((request) => !request.followRedirects), isTrue);
  });

  test('pictures are never fetched in the clear', () {
    expect(ApiConfig.mediaUrl('HTTP://a.b/c.png'), 'https://a.b/c.png');
    expect(ApiConfig.mediaUrl('//a.b/c.png'), 'https://a.b/c.png');
    expect(ApiConfig.mediaUrl('https://a.b/http://c'), 'https://a.b/http://c');
  });

  test('reads are repeated once, changes never', () async {
    respond = (attempt) => attempt == 1
        ? throw http.ClientException('dropped')
        : json({
            'data': {'a': 1},
          });
    expect(await api.query('{ a }'), {'a': 1});
    expect(requests, hasLength(2));

    requests.clear();
    api.token = 'token';
    await expectLater(
      api.mutate('mutation { a }'),
      throwsA(isA<NetworkException>()),
    );
    expect(requests, hasLength(1));
  });

  test('changes need an account', () {
    expect(
      () => api.mutate('mutation { a }'),
      throwsA(isA<NotSignedInException>()),
    );
    expect(requests, isEmpty);
  });

  test('says when a change may have been made after all', () async {
    api.token = 'token';
    Future<NetworkException> failure(Exception reason) async {
      respond = (_) => throw reason;
      try {
        await api.mutate('mutation { a }');
      } on NetworkException catch (error) {
        return error;
      }
      throw StateError('It worked');
    }

    expect(
      (await failure(TimeoutException('slow'))).mayHaveArrived,
      isTrue,
    );
    expect(
      (await failure(
        const SocketException('Software caused connection abort'),
      )).mayHaveArrived,
      isTrue,
    );
    expect(
      (await failure(
        const SocketException("Failed host lookup: 'www.lesswrong.com'"),
      )).mayHaveArrived,
      isFalse,
    );
    respond = (_) => throw TimeoutException('slow');
    for (final harmless in [
      () => api.query('{ a }'),
      () => api.mutate('mutation { login }', requiresSignIn: false),
    ]) {
      await expectLater(
        harmless(),
        throwsA(
          isA<NetworkException>().having(
            (error) => error.mayHaveArrived,
            'mayHaveArrived',
            isFalse,
          ),
        ),
      );
    }
  });

  test('prefers partial data over its errors', () async {
    respond = (_) => json({
      'data': {
        'a': {'b': 1, 'c': null},
      },
      'errors': [
        {'message': 'c failed'},
      ],
    });
    final answer = await api.read('{ a { b c } }');
    expect(answer.data.object('a')!['b'], 1);
    expect(answer.isPartial, isTrue);
  });

  test('does not pass a failure off as there being nothing', () async {
    respond = (_) => json({
      'data': {'comments': <Object>[], 'answers': null},
      'errors': [
        {'message': 'answers failed'},
      ],
    });
    await expectLater(
      api.query('{ comments answers }'),
      throwsA(isA<RequestRejectedException>()),
    );
  });

  test('explains failures', () async {
    Future<Object?> failure(http.Response response) async {
      respond = (_) => response;
      try {
        await api.query('{ a }');
      } on ApiException catch (error) {
        return error;
      }
      return null;
    }

    http.Response error(String message) => json({
      'data': {'a': null},
      'errors': [
        {'message': message},
      ],
    });

    expect(
      await failure(error('app.operation_not_allowed')),
      isA<NotFoundException>(),
    );
    expect(
      await failure(error('{"message":"Too fast"}')),
      isA<RequestRejectedException>().having(
        (error) => error.message,
        'message',
        'Too fast',
      ),
    );
    expect(
      await failure(http.Response('', 429, headers: {'retry-after': '7'})),
      isA<ThrottledException>().having(
        (error) => error.retryAfter,
        'retryAfter',
        const Duration(seconds: 7),
      ),
    );
    expect(
      await failure(
        http.Response(
          '<html>',
          502,
          headers: {'content-type': 'text/html'},
        ),
      ),
      isA<ServerException>(),
    );
    expect(await failure(json([])), isA<MalformedResponseException>());
  });

  group('the cache', () {
    late DocumentCache cache;
    late CachedApi cached;
    final query = GraphqlQuery('query A { a }');

    setUp(() async {
      cache = DocumentCache(await openTestDatabase());
      cached = CachedApi(api, cache);
    });

    test('comes first, then the server', () async {
      var value = 1;
      respond = (_) => json({
        'data': {'a': value++},
      });
      await cached.fetch(query);
      final snapshots = await cached.watch(query).toList();
      expect(snapshots.map((snapshot) => snapshot.data['a']), [1, 2]);
      expect(snapshots.map((snapshot) => snapshot.isFresh), [false, true]);
    });

    test('finds what was saved, whatever was asked for since', () async {
      GraphqlQuery saved(String operation) =>
          GraphqlQuery(operation, cacheKey: 'post/p');
      respond = (_) => json({
        'data': {'a': 1},
      });
      await cached.fetch(saved('query A { a }'));
      final first = await cached.watch(saved('query A { a b }')).first;
      expect(first.isFresh, isFalse);
      expect(first.data, {'a': 1});
    });

    test('does not keep what was asked for by somebody else', () async {
      final answer = Completer<http.Response>();
      respond = (_) => answer.future;
      api.token = 'token';
      final response = cached.fetch(query);
      await pumpEventQueue();
      api.token = null;
      answer.complete(
        json({
          'data': {'a': 1},
        }),
      );
      await response;
      expect(await cache.read(query.cacheKey), isNull);
    });
  });
}
