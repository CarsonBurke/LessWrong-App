import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/storage/storage.dart';

import '../support/test_database.dart';

void main() {
  late DocumentCache cache;
  late LessWrongApi api;
  late CachedApi cached;
  late Json answer;

  setUp(() async {
    cache = DocumentCache(await openTestDatabase());
    api = LessWrongApi(
      client: MockClient(
        (_) async => http.Response(
          jsonEncode(answer),
          200,
          headers: {'content-type': 'application/json'},
        ),
      ),
    );
    cached = CachedApi(api, cache);
  });

  test('an answer with gaps never replaces a whole one', () async {
    final query = GraphqlQuery('{ a { b } }');
    final gaps = {
      'data': {
        'a': {'b': null},
      },
      'errors': [
        {'message': 'b failed'},
      ],
    };
    Future<Json?> stored() async =>
        (await cache.read(query.cacheKey))?.json.object('a');

    answer = gaps;
    await cached.fetch(query);
    expect(await stored(), {'b': null}, reason: 'better than nothing');

    answer = {
      'data': {
        'a': {'b': 1},
      },
    };
    await cached.fetch(query);
    expect(await stored(), {'b': 1});

    answer = gaps;
    expect((await cached.fetch(query)).object('a'), {'b': null});
    expect(await stored(), {'b': 1});
  });

  test('what arrives while signing out is not kept', () async {
    final writing = cache.write('inbox', {'private': true});
    await cache.clear();
    await writing;
    expect(await cache.read('inbox'), isNull);
  });

  test('a post stored from another sequence has no neighbours', () async {
    Json post(String sequence, String next) => {
      'data': {
        'post': {
          'result': {
            '_id': 'p',
            'sequence': {'_id': sequence, 'title': sequence},
            'nextPost': {'_id': next},
          },
        },
      },
    };
    final posts = PostsRepository(api, cached);
    answer = post('one', 'after-in-one');
    await posts.fetchPost('p', sequenceId: 'one');

    answer = post('two', 'after-in-two');
    expect(
      await posts
          .watchPost('p', sequenceId: 'two')
          .map((snapshot) => snapshot.data.next?.id)
          .toList(),
      [null, 'after-in-two'],
    );
    expect(
      await posts
          .watchPost('p', sequenceId: 'two')
          .map((snapshot) => snapshot.data.next?.id)
          .toList(),
      ['after-in-two', 'after-in-two'],
    );
  });
}
