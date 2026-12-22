import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/models/models.dart';

void main() {
  const review = AnnualReview(2025);

  test('goes through its phases at eight in the morning UTC', () {
    for (final (moment, phase) in [
      ('2026-12-01T08:00:00Z', ReviewPhase.nominations),
      ('2026-12-16T07:59:59Z', ReviewPhase.nominations),
      ('2026-12-16T08:00:00Z', ReviewPhase.reviews),
      ('2027-01-21T08:00:00Z', ReviewPhase.voting),
      ('2027-02-06T08:00:00Z', ReviewPhase.results),
      ('2027-02-10T08:00:00Z', ReviewPhase.complete),
    ]) {
      final now = DateTime.parse(moment);
      expect(review.phaseAt(now), phase, reason: moment);
      expect(
        review.acceptsVotesAt(now),
        phase.index < ReviewPhase.results.index,
        reason: moment,
      );
    }
  });

  test('takes no votes before it starts', () {
    expect(
      review.acceptsVotesAt(DateTime.parse('2026-12-01T07:59:59Z')),
      isFalse,
    );
  });

  test('stays the latest until the next one starts', () {
    int latest(String now) => AnnualReview.latest(DateTime.parse(now)).year;
    expect(latest('2026-12-01T07:59:59Z'), 2024);
    expect(latest('2026-12-01T08:00:00Z'), 2025);
    expect(latest('2027-01-15T00:00:00Z'), 2025);
    // Already December in Kiribati, but not in Berkeley.
    expect(latest('2026-12-01T00:30:00+14:00'), 2024);
  });

  test('is open to accounts from before the year, for posts by others', () {
    final now = DateTime.utc(2026, 12, 20);
    const author = UserBrief(id: 'author', displayName: 'A', slug: 'a');
    Post post({int year = 2025}) => Post(
      id: 'p',
      title: 'P',
      slug: 'p',
      author: author,
      postedAt: DateTime.utc(year, 6),
    );
    bool canVote(
      Post post, {
      String user = 'me',
      int joined = 2020,
      DateTime? at,
    }) => review.canVoteOn(
      post,
      userId: user,
      joined: DateTime.utc(joined, 6),
      now: at ?? now,
    );
    expect(canVote(post()), isTrue);
    expect(canVote(post(year: 2024)), isFalse);
    expect(canVote(post(), user: 'author'), isFalse);
    expect(canVote(post(), joined: 2025), isFalse);
    expect(canVote(post(), at: DateTime.utc(2027, 3)), isFalse);
  });

  test('numbers votes as the site does', () {
    expect(ReviewVote.neutral.score, 4);
    expect(ReviewVote.veryImportant.score, 7);
    for (final vote in ReviewVote.values) {
      expect(ReviewVote.ofScore(vote.score), vote);
    }
    expect(ReviewVote.ofScore(0), isNull);
    expect(ReviewVote.ofScore(null), isNull);
    expect(ReviewVote.ofScore(8), isNull);
  });
}
