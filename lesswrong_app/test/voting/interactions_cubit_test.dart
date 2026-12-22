import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:mocktail/mocktail.dart';

class _MockVotes extends Mock implements VotesRepository {}

class _MockPosts extends Mock implements PostsRepository {}

class _MockSubscriptions extends Mock implements SubscriptionsRepository {}

void main() {
  const user = UserBrief(id: 'me', displayName: 'Me', slug: 'me');
  const original = Votes(score: 10);
  final up = original.withVote(VoteStrength.smallUpvote, user);
  final strong = original.withVote(VoteStrength.bigUpvote, user);
  const settled = Duration(seconds: 1);

  setUpAll(() {
    registerFallbackValue(DocumentKind.post);
    registerFallbackValue(VoteStrength.neutral);
    registerFallbackValue(ReviewVote.neutral);
  });

  late _MockVotes votes;
  late _MockPosts posts;
  late InteractionsCubit cubit;
  late List<({VoteStrength vote, Completer<Votes> answer})> sent;

  setUp(() {
    votes = _MockVotes();
    posts = _MockPosts();
    cubit = InteractionsCubit(votes, posts, _MockSubscriptions());
    sent = [];
    when(
      () => votes.vote(
        any(),
        any(),
        vote: any(named: 'vote'),
        extendedVote: any(named: 'extendedVote'),
      ),
    ).thenAnswer((call) {
      final answer = Completer<Votes>();
      sent.add((
        vote: call.namedArguments[#vote] as VoteStrength,
        answer: answer,
      ));
      return answer.future;
    });
  });

  void vote(Votes updated) => cubit.setVotes(
    DocumentKind.post,
    'p',
    original: original,
    updated: updated,
    user: user,
  );

  Votes shown() => cubit.state.votesOf('p', original);

  test('shows a vote at once and sends only where it ends up', () {
    fakeAsync((async) {
      vote(up);
      expect(shown(), up);
      vote(strong);
      async.elapse(settled);
      expect(sent.map((request) => request.vote), [VoteStrength.bigUpvote]);

      // Somebody else voted too.
      const confirmed = Votes(score: 99, mine: VoteStrength.bigUpvote);
      sent.single.answer.complete(confirmed);
      async.flushMicrotasks();
      expect(shown(), confirmed);
    });
  });

  group('bookmarks', () {
    late List<({bool value, Completer<void> answer})> saves;

    setUp(() {
      saves = [];
      when(
        () => votes.setBookmarked(
          any(),
          any(),
          isBookmarked: any(named: 'isBookmarked'),
        ),
      ).thenAnswer((call) {
        final answer = Completer<void>();
        saves.add((
          value: call.namedArguments[#isBookmarked] as bool,
          answer: answer,
        ));
        return answer.future;
      });
    });

    Future<void> tap({required bool value}) =>
        cubit.setBookmarked(DocumentKind.post, 'p', isBookmarked: value);
    bool isBookmarked() => cubit.state.isBookmarked('p', original: false);

    test('end up as the last tap left them', () async {
      final first = tap(value: true);
      await tap(value: false);
      expect(isBookmarked(), isFalse);
      expect(saves, hasLength(1));
      saves.single.answer.complete();
      await pumpEventQueue();
      expect(saves.map((save) => save.value), [true, false]);
      saves.last.answer.complete();
      await first;
      expect(isBookmarked(), isFalse);
    });

    test('of one account do not concern the next', () async {
      final first = tap(value: true);
      cubit.reset();
      saves.single.answer.completeError(const NetworkException('offline'));
      await first;
      expect(isBookmarked(), isFalse);
      expect(cubit.state.failure, isNull);
    });
  });

  test('takes a refused vote back and says so', () {
    fakeAsync((async) {
      vote(up);
      async.elapse(settled);
      sent.single.answer.completeError(const NetworkException('offline'));
      async.flushMicrotasks();
      expect(shown(), original);
      expect(cubit.state.failure!.error, isA<NetworkException>());
    });
  });

  test('sends changes of mind one after another', () {
    fakeAsync((async) {
      vote(up);
      async.elapse(settled);
      vote(strong);
      async.elapse(settled);
      expect(sent, hasLength(1), reason: 'the first is still under way');

      sent[0].answer.complete(up);
      async.flushMicrotasks();
      expect(shown(), strong, reason: 'the older answer is out of date');
      expect(sent[1].vote, VoteStrength.bigUpvote);
      sent[1].answer.complete(strong);
      async.flushMicrotasks();
      expect(shown(), strong);
    });
  });

  test('falls back to the last vote that did get through', () {
    fakeAsync((async) {
      vote(up);
      async.elapse(settled);
      vote(strong);
      sent[0].answer.complete(up);
      async.elapse(settled);
      sent[1].answer.completeError(const NetworkException('offline'));
      async.flushMicrotasks();
      expect(shown(), up);
    });
  });

  test('an answer for the previous account is ignored', () {
    fakeAsync((async) {
      vote(up);
      async.elapse(settled);
      cubit.reset();
      sent.single.answer.complete(up);
      async.flushMicrotasks();
      expect(shown(), original);
    });
  });

  test('sends what is unsent when closed', () {
    fakeAsync((async) {
      vote(up);
      unawaited(cubit.close());
      async.flushMicrotasks();
      expect(sent, hasLength(1));
    });
  });

  test('newer votes from elsewhere replace those made here', () {
    fakeAsync((async) {
      vote(up);
      cubit.forgetVotes('p');
      expect(cubit.state.votesOf('p', strong), strong);
      async.elapse(settled);
      expect(sent, isEmpty);
    });
  });

  test('a refused review vote goes back to the one before', () async {
    ReviewVote? shown() => cubit.state.reviewVoteOf('p', null);
    Future<void> vote(ReviewVote vote) =>
        cubit.setReviewVote('p', vote, original: null, year: 2025);
    final answers = [
      () async {},
      () async => throw const NetworkException('offline'),
    ].iterator;
    when(
      () => votes.voteInReview(any(), any(), year: any(named: 'year')),
    ).thenAnswer((_) => (answers..moveNext()).current());
    await vote(ReviewVote.good);
    expect(shown(), ReviewVote.good);
    final change = vote(ReviewVote.important);
    expect(shown(), ReviewVote.important);
    await change;
    expect(shown(), ReviewVote.good);
    expect(cubit.state.failure, isNotNull);
  });

  test('takes back a bookmark that could not be saved', () async {
    when(
      () => votes.setBookmarked(
        any(),
        any(),
        isBookmarked: any(named: 'isBookmarked'),
      ),
    ).thenAnswer((_) async => throw const NetworkException('offline'));
    final change = cubit.setBookmarked(
      DocumentKind.post,
      'p',
      isBookmarked: true,
    );
    expect(cubit.state.isBookmarked('p', original: false), isTrue);
    await change;
    expect(cubit.state.isBookmarked('p', original: false), isFalse);
    expect(cubit.state.failure, isNotNull);
  });
}
