@Tags(['live'])
library;

import 'package:collection/collection.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/storage/storage.dart';

import 'support/test_database.dart';

/// Reads from the real site, signed out, to prove that responses still parse
/// into something sensible. Excluded from ordinary runs; use
/// `flutter test --run-skipped -t live`.
void main() {
  late LessWrongApi api;
  late CachedApi cached;

  setUp(() async {
    api = LessWrongApi();
    cached = CachedApi(api, DocumentCache(await openTestDatabase()));
  });
  tearDown(() => api.close());

  Future<T> latest<T>(Stream<Snapshot<T>> stream) async =>
      (await stream.last).data;

  test('posts and their comments', () async {
    final posts = PostsRepository(api, cached);
    final feeds = await Future.wait([
      latest(posts.watchFeed(PostFeed.frontpage(const FilterSettings()))),
      latest(posts.watchFeed(const PostFeed.latest())),
      latest(posts.watchFeed(const PostFeed.curated())),
      latest(posts.watchFeed(PostFeed.top(TopPeriod.week))),
      latest(posts.watchFeed(const PostFeed.upcomingEvents())),
      latest(posts.watchFeed(const PostFeed.questions())),
    ]);
    for (final feed in feeds) {
      expect(feed, isNotEmpty);
      expect(feed.first.title, isNotEmpty);
    }

    final popular = feeds[3].first;
    final detail = await latest(posts.watchPost(popular.id));
    expect(detail.html, isNotEmpty);
    expect(detail.post.author, isNotNull);

    final comments = await latest(
      CommentsRepository(api, cached).watchForPost(popular.id),
    );
    expect(comments, isNotEmpty);
  });

  test('comment feeds', () async {
    final repository = CommentsRepository(api, cached);
    final feeds = await Future.wait([
      for (final feed in CommentFeed.values) latest(repository.watchFeed(feed)),
    ]);
    for (final feed in feeds) {
      expect(feed, isNotEmpty);
      expect(feed.first.html, isNotEmpty);
    }
    final discussion = await latest(repository.watchRecentDiscussion());
    expect(discussion.items.expand((thread) => thread.comments), isNotEmpty);
  });

  test('library, tags and users', () async {
    final library = LibraryRepository(api, cached);
    final winners = await latest(library.watchReviewWinners());
    expect(winners.length, greaterThan(100));
    expect(winners.where((winner) => winner.artUrl != null), isNotEmpty);
    expect(await latest(library.watchSpotlight()), isNotNull);
    expect(
      (await latest(library.watchCollections())).map((c) => c.slug),
      LibraryRepository.collectionSlugs,
    );
    final codex = await latest(library.watchCollection('codex'));
    expect(codex.books, isNotEmpty);
    final sequences = await latest(library.watchCuratedSequences());
    final sequence = await latest(library.watchSequence(sequences.first.id));
    expect(sequence.posts, isNotEmpty);

    final tags = TagsRepository(api, cached);
    expect(await latest(tags.watchCore()), hasLength(greaterThan(5)));
    expect((await latest(tags.watchPage('ai'))).html, isNotEmpty);

    final user = await latest(
      UsersRepository(api, cached).watchProfile('eliezer_yudkowsky'),
    );
    expect(user.postCount, greaterThan(100));
  });

  test('search', () async {
    final search = SearchRepository(api);
    for (final index in [null, ...SearchIndex.values]) {
      final results = await search.search('bayes', index: index);
      expect(results.hits, isNotEmpty, reason: '$index');
      expect(results.hits.first.title, isNotEmpty, reason: '$index');
    }
    final byKarma = await search.search(
      'bayes',
      index: SearchIndex.posts,
      sort: SearchSort.karma,
    );
    final scores = [for (final hit in byKarma.hits) hit.score];
    expect(scores, orderedEquals(scores.sorted((a, b) => b - a)));
  });
}
