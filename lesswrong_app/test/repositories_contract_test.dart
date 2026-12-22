import 'dart:convert';

import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/storage/storage.dart';

import 'support/schema_validator.dart';
import 'support/test_database.dart';

/// Runs every request the app can make past LessWrong's real schema.
class _NoFiles extends Fake implements BaseCacheManager {}

void main() {
  final validator = SchemaValidator.load();
  late List<String> requests;
  late List<String> problems;
  late LessWrongApi api;
  late CachedApi cached;

  setUp(() async {
    requests = [];
    problems = [];
    api = LessWrongApi(
      client: MockClient((request) async {
        final body = (jsonDecode(request.body) as Map).cast<String, dynamic>();
        final document = body['query'] as String;
        requests.add(document);
        final name = document.split('{').first.trim();
        // Collected rather than thrown here, where the transport would report
        // them as connection errors.
        problems.addAll([
          for (final problem in validator.validate(
            document,
            (body['variables'] as Map).cast<String, Object?>(),
          ))
            '$name: $problem',
        ]);
        // An empty answer is enough: this is about what is asked. Collections
        // and followed documents are looked up in two steps, so the first has
        // to lead somewhere.
        return http.Response(
          jsonEncode({
            'data': {
              '__typename': 'Query',
              'collections': {
                'results': [
                  {'_id': 'c', 'slug': 'rationality'},
                ],
              },
              'tagRels': {
                'results': [
                  {'_id': 'r', 'tagId': 't', 'currentUserVote': 'smallUpvote'},
                ],
              },
              for (final kind in SubscriptionKind.values)
                kind.name: {
                  'results': [
                    {'_id': 's', 'documentId': 'g'},
                  ],
                },
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    )..token = 'token';
    cached = CachedApi(api, DocumentCache(await openTestDatabase()));
  });

  test('the quick takes of a profile leave out the replies', () async {
    final asked = <Json>[];
    final comments = CommentsRepository(
      LessWrongApi(
        client: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          asked.add((body['variables'] as Json).object('selector')!);
          return http.Response('{"data": {}}', 200);
        }),
      ),
      cached,
    );
    await comments.fetchByUser('u', offset: 25, quickTakesOnly: true);
    await comments.fetchByUser('u', offset: 25);
    expect(asked.map((selector) => selector.keys.single), [
      'topShortform',
      'profileComments',
    ]);
  });

  test('removing a topic from a post withdraws the vote for it', () async {
    const topic = TagBrief(id: 't', name: 'AI', slug: 'ai');
    const saved = PostDraft(title: 'T', tags: [topic]);
    Future<Iterable<String>> withdrawals(PostDraft draft) async {
      requests.clear();
      try {
        await PostsRepository(api, cached).update('p', draft, from: saved);
      } on ApiException {
        // There was no post in the response.
      }
      expect(problems, isEmpty);
      return requests.where((document) => document.contains('WithdrawTag'));
    }

    expect(await withdrawals(const PostDraft(title: 'T')), hasLength(1));
    expect(requests.last, contains('updatePost'));
    expect(
      await withdrawals(
        const PostDraft(
          title: 'T',
          tags: [TagBrief(id: 't', name: 'AI', slug: 'ai', postCount: 9)],
        ),
      ),
      isEmpty,
      reason: 'the same topic, though picked anew',
    );
  });

  /// Runs [calls], ignoring failures to parse the empty response.
  Future<void> check(List<Future<Object?> Function()> calls) async {
    for (final call in calls) {
      final before = requests.length;
      try {
        await call();
      } on ApiException {
        // Expected: there was nothing in the response.
        // Parsing an empty response is no concern of this test.
        // ignore: avoid_catching_errors
      } on TypeError {
        // Likewise.
      }
      expect(requests.length, greaterThan(before), reason: 'No request made');
    }
    expect(problems.toSet(), isEmpty);
  }

  test('posts', () async {
    final posts = PostsRepository(api, cached);
    const settings = FilterSettings(
      topics: [TopicFilter(tagId: 't', tagName: 'AI', mode: 'Reduced')],
    );
    final feeds = [
      PostFeed.frontpage(settings),
      const PostFeed.latest(),
      const PostFeed.curated(),
      for (final period in TopPeriod.values) PostFeed.top(period),
      for (final sort in PostSort.values) PostFeed.byUser('u', sort: sort),
      PostFeed.withTag('t', 'AI'),
      PostFeed.withTag('t', 'AI', sort: PostSort.top),
      const PostFeed.questions(),
      PostFeed.linkingTo('p'),
      PostFeed.drafts('u'),
      const PostFeed.upcomingEvents(),
      PostFeed.nearbyEvents(latitude: 1.5, longitude: 2),
      PostFeed.inGroup('g'),
      PostFeed.inGroup('g', eventsOnly: true),
      PostFeed.onDay(DateTime(2026)),
    ];
    const draft = PostDraft(
      title: 'Title',
      markdown: 'Body',
      tags: [TagBrief(id: 't', name: 'AI', slug: 'ai')],
    );
    await check([
      for (final feed in feeds) () => posts.watchFeed(feed).last,
      () => posts.fetchFeed(const PostFeed.latest(), offset: 25),
      () => posts.watchRecommended().last,
      () => posts.fetchMoreRecommended(
        (batchIds: const ['a', null], shownIds: const ['p']),
      ),
      () => posts.watchBookmarked(25).last,
      () => posts.fetchBookmarked(offset: 25, limit: 25),
      () => posts.watchPost('p').last,
      () => posts.fetchPost('p', sequenceId: 's'),
      () => posts.fetchPostBrief('p'),
      () => posts.fetchPostBySlug('slug'),
      () => posts.fetchPostByLegacyId('2k'),
      () => posts.fetchWidget('w'),
      () => posts.watchPrediction('q').last,
      () => posts.predict('q', 60),
      () => posts.predict('q', null),
      () => posts.watchReadHistory().last,
      () => posts.markRead('p', isRead: true),
      () => posts.markCommentsRead('p'),
      () => posts.setHidden('p', isHidden: true),
      () => posts.create(draft),
      () => posts.update('p', draft, from: const PostDraft()),
      () => posts.update('p', draft, from: draft),
      () => posts.discardDraft('p'),
      () => posts.fetchForEditing('p', userId: 'u'),
      () => posts.rsvp('p', name: 'Me', response: 'yes'),
      () => posts.cancelRsvp('p', name: 'Me', userId: 'u'),
    ]);
  });

  test('the annual review', () async {
    final reviews = ReviewRepository(api, cached);
    const review = AnnualReview(2025);
    await check([
      for (final phase in ReviewPhase.values)
        () => reviews.watchCandidates(review, phase).last,
      () => reviews.watchReviews(review, limit: 20).last,
      () => reviews.fetchReviews(review, limit: 20, offset: 20),
      () => reviews.fetchVote('p', userId: 'u'),
      () => VotesRepository(api).voteInReview('p', ReviewVote.good, year: 2025),
      () => CommentsRepository(api, cached).create(
        markdown: 'Held up',
        postId: 'p',
        reviewYear: 2025,
      ),
    ]);
  });

  test('comments', () async {
    final comments = CommentsRepository(api, cached);
    await check([
      () => comments.watchForPost('p').last,
      () => comments.watchForTag('t').last,
      for (final feed in CommentFeed.values)
        () => comments.watchFeed(feed).last,
      () => comments.watchByUser('u').last,
      () => comments.fetchByUser(
        'u',
        offset: 25,
        quickTakesOnly: true,
        topFirst: true,
      ),
      () => comments.watchThread('c').last,
      () => comments.fetchComment('c'),
      () => comments.watchRecentDiscussion().last,
      () => comments.fetchRecentDiscussion(
        (cutoff: '2026-01-01T00:00:00.000Z', offset: 20),
      ),
      () => comments.watchFollowing().last,
      () => comments.fetchFollowing(
        (cutoff: '2026-01-01T00:00:00.000Z', offset: 20),
      ),
      () => comments.watchBookmarked().last,
      () => comments.create(markdown: 'Hi', postId: 'p', parentId: 'c'),
      () => comments.create(markdown: 'Hi', postId: 'p', isAnswer: true),
      () => comments.create(markdown: 'Hi', tagId: 't'),
      () => comments.create(markdown: 'Hi', isQuickTake: true),
      () => comments.edit('c', 'Hello'),
      () => comments.setRetracted('c', isRetracted: true),
      () => comments.delete('c'),
      () => comments.fetchForEditing('c'),
      () => comments.report(link: '/x', description: 'spam', commentId: 'c'),
    ]);
  });

  test('tags, library and users', () async {
    final tags = TagsRepository(api, cached);
    final library = LibraryRepository(api, cached);
    final users = UsersRepository(api, cached);
    await check([
      () => tags.watchPage('ai').last,
      () => tags.watchLens('l').last,
      () => tags.fetchOnPost('p'),
      () => tags.addToPost('t', postId: 'p'),
      () => tags.watchCore().last,
      () => tags.watchAll().last,
      () => tags.fetchAll(offset: 100),
      () => library.watchSequence('s').last,
      () => library.watchCollections().last,
      () => library.watchCollection('rationality').last,
      () => library.watchCuratedSequences().last,
      () => library.watchCommunitySequences().last,
      () => library.fetchCommunitySequences(offset: 25),
      () => library.watchSequencesByUser('u').last,
      () => library.watchSpotlight().last,
      () => library.watchContinueReading().last,
      () => library.updateContinueReading('s', 'p'),
      () => library.watchReviewWinners().last,
      () => users.watchProfile('slug').last,
      () => users.fetchBrief('u'),
      () => users.fetchBioForEditing('u'),
      () => users.updateBio('u', 'Hi'),
      () => users.updateUser('u', {
        'frontpageFilterSettings': const FilterSettings().toJson(),
      }),
    ]);
  });

  test('narrations', () async {
    final narrations = NarrationsRepository(api, cached, _NoFiles());
    await check([
      narrations.voices,
      () => narrations.prepare('p'),
      () => narrations.existing('s', NarrationVoice.authorId),
      () => narrations.generate('n', NarrationVoice.authorId),
    ]);
  });

  test('subscriptions', () async {
    final subscriptions = SubscriptionsRepository(api, cached);
    await check([
      () => subscriptions.fetch([
        for (final kind in SubscriptionKind.values) kind.to('a'),
        SubscriptionKind.userPosts.to('b'),
      ], userId: 'u'),
      () => subscriptions.set(SubscriptionKind.userPosts.to('d'), isOn: true),
      () => subscriptions.watchAll('u').last,
    ]);
    expect(requests.last, contains('Localgroupsg'));
  });

  test('inbox and votes', () async {
    final inbox = InboxRepository(api, cached);
    final votes = VotesRepository(api);
    await check([
      inbox.fetchUnreadCount,
      () => inbox.watchNotifications('u').last,
      () => inbox.fetchNotifications('u', offset: 30),
      () => inbox.markNotificationRead('n'),
      () => inbox.markNotificationsSeen('u', DateTime(2026)),
      () => inbox.watchConversations('u').last,
      () => inbox.fetchConversations('u', offset: 30),
      () => inbox.watchConversation('c').last,
      () => inbox.markConversationRead('c'),
      () => inbox.sendMessage('c', 'Hi'),
      () => inbox.startConversation(['u']),
      inbox.fetchKarmaReport,
      () => inbox.acknowledgeKarma(const KarmaReport()),
      for (final kind in DocumentKind.values) ...[
        () => votes.vote(kind, 'd', vote: VoteStrength.bigUpvote),
        () => votes.setBookmarked(kind, 'd', isBookmarked: true),
      ],
    ]);
  });
}
