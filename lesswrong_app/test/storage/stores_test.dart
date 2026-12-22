import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/test_database.dart';

void main() {
  late Database db;
  setUp(() async => db = await openTestDatabase());
  tearDown(() => db.close());

  group('ReadingStore', () {
    const post = Post(id: 'p', title: 'Post', slug: 'post');
    final monday = DateTime(2026, 1, 5, 12);

    test('knows when the reader was last here', () async {
      final store = ReadingStore(db);
      expect((await store.open(post, now: monday)).previousOpenedAt, isNull);
      // Stepping out for a moment is not a new visit.
      final soon = monday.add(const Duration(minutes: 10));
      expect((await store.open(post, now: soon)).previousOpenedAt, isNull);
      final later = monday.add(const Duration(days: 1));
      expect((await store.open(post, now: later)).previousOpenedAt, soon);
    });

    test('keeps the place when a post is opened again', () async {
      final store = ReadingStore(db);
      await store.open(post, now: monday);
      const place = ReadingPosition(block: 7, alignment: 0.25, fraction: 0.5);
      await store.savePosition('p', place);
      await store.saveListenedTo('p', const Duration(seconds: 90));
      final reading = await store.open(post);
      expect(reading.position, place);
      expect(reading.listenedTo, const Duration(seconds: 90));
    });

    test('lists what is unfinished', () async {
      final store = ReadingStore(db);
      for (final (index, fraction) in [0.0, 0.5, 1.0].indexed) {
        await store.open(
          Post(id: '$index', title: '$index'),
          now: monday.add(Duration(hours: index)),
        );
        await store.savePosition('$index', ReadingPosition(fraction: fraction));
      }
      expect(
        (await store.history()).map((reading) => reading.post.id),
        ['2', '1', '0'],
      );
      expect(
        (await store.history(inProgressOnly: true)).single.post.title,
        '1',
      );
      await store.clear();
      expect(await store.history(), isEmpty);
    });
  });

  group('DraftStore', () {
    test('a blank draft is no draft', () async {
      final store = DraftStore(db);
      const key = DraftKey.quickTake();
      await store.write(key, 'Hm');
      expect(await store.read(key), 'Hm');
      await store.write(key, '  ');
      expect(await store.read(key), isNull);
      expect(await store.all(), isEmpty);
    });

    test('an edit remembers what it was begun from', () async {
      final store = DraftStore(db);
      const key = DraftKey.edit('c');
      await store.write(key, 'Mine', base: 'Theirs');
      expect((await store.find(key))!.base, 'Theirs');
      expect((await store.all()).single.base, 'Theirs');
      await store.write(key, 'Mine');
      expect((await store.find(key))!.base, isNull);
    });

    test('drafts of the first version are still there', () async {
      final folder = await Directory.systemTemp.createTemp('drafts');
      addTearDown(() => folder.delete(recursive: true));
      final path = '${folder.path}/lesswrong.db';
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) => db.execute('''
            CREATE TABLE drafts (
              account TEXT NOT NULL,
              key TEXT NOT NULL,
              text TEXT NOT NULL,
              updated_at INTEGER NOT NULL,
              PRIMARY KEY (account, key)
            ) WITHOUT ROWID'''),
        ),
      );
      const key = DraftKey.edit('c');
      await old.insert('drafts', {
        'account': '',
        'key': key.value,
        'text': 'Old',
        'updated_at': 0,
      });
      await old.insert('drafts', {
        'account': '',
        'key': 'post/null',
        'text': 'New post',
        'updated_at': 0,
      });
      await old.close();
      final upgraded = await LocalDatabase.open(
        factory: databaseFactoryFfi,
        path: path,
      );
      addTearDown(upgraded.close);
      final store = DraftStore(upgraded);
      expect(await store.read(key), 'Old');
      expect(await store.read(const DraftKey.newPost('0')), 'New post');
      await store.write(key, 'New', base: 'Theirs');
      expect((await store.find(key))!.base, 'Theirs');
    });

    test('drafts are only for whoever wrote them', () async {
      const key = DraftKey.quickTake();
      await DraftStore(db, account: 'ann').write(key, 'By Ann');
      final other = DraftStore(db, account: 'bo');
      expect(await other.read(key), isNull);
      expect(await other.all(), isEmpty);
      await other.write(key, 'By Bo');
      await other.discard(key);
      expect(await DraftStore(db, account: 'ann').read(key), 'By Ann');
    });

    test('every draft with a page of its own leads there', () {
      final locations = {
        const DraftKey.newPost('a'): '/compose/post?draft=a',
        const DraftKey.post('p'): '/compose/post?id=p',
        const DraftKey.message('c'): '/inbox/c',
        const DraftKey.bio('ada'): '/users/ada',
        const DraftKey.reply(postId: 'p'): null,
        const DraftKey.reply(postId: 'p', parentId: 'review'): '/posts/p',
        const DraftKey.quickTake(): null,
      };
      for (final MapEntry(:key, :value) in locations.entries) {
        expect(key.location, value, reason: key.value);
      }
    });

    test('every draft of a comment knows what it is for', () {
      final subjects = {
        const DraftKey.reply(postId: 'p'): (CommentDraftKind.comment, 'p'),
        const DraftKey.reply(postId: 'p', parentId: 'answer'): (
          CommentDraftKind.answer,
          'p',
        ),
        const DraftKey.reply(postId: 'p', parentId: 'c'): (
          CommentDraftKind.reply,
          'c',
        ),
        const DraftKey.reply(postId: null, parentId: 'c'): (
          CommentDraftKind.reply,
          'c',
        ),
        const DraftKey.topic('t'): (CommentDraftKind.topic, 't'),
        const DraftKey.edit('c'): (CommentDraftKind.edit, 'c'),
      };
      for (final MapEntry(:key, value: (kind, id)) in subjects.entries) {
        expect(key.commentSubject, (kind: kind, id: id), reason: key.value);
      }
      expect(const DraftKey.quickTake().commentSubject, isNull);
      expect(const DraftKey.message('m').commentSubject, isNull);
    });
  });

  group('DocumentCache', () {
    test('returns what was stored, however long', () async {
      final cache = DocumentCache(db);
      final json = {'text': 'ünï😀' * 300000};
      await cache.write('key', json);
      expect((await cache.read('key'))!.json, json);
      expect(await cache.read('other'), isNull);
    });

    test('drops the least recently used, but never what is saved', () async {
      final cache = DocumentCache(db, maxBytes: 250);
      final filler = 'x' * 90;
      for (final key in ['saved', 'old', 'used', 'new']) {
        await cache.write(key, {'text': filler});
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      await cache.setPinned(['saved'], pinned: true);
      await cache.read('used');
      await cache.evict();
      expect(await cache.read('old'), isNull);
      for (final key in ['saved', 'used', 'new']) {
        expect(await cache.read(key), isNotNull, reason: key);
      }
      await cache.clear();
      expect(await cache.read('saved'), isNotNull);
      expect(await cache.read('new'), isNull);
    });
  });
}
