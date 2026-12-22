import 'package:lesswrong_app/models/models.dart';

/// Ways to go through the posts under review.
enum ReviewOrder {
  /// What the user can judge right away first: unvoted posts they have read,
  /// and that somebody has written about.
  needsVote(isPersonal: true),

  /// Well-liked posts that would miss the final vote as things stand.
  needsReview,
  score,
  yourVote(isPersonal: true),
  reviews;

  const ReviewOrder({this.isPersonal = false});

  /// What helps the review along most at [phase], for those who can vote.
  factory ReviewOrder.defaultFor(
    ReviewPhase phase, {
    required bool isSignedIn,
  }) => switch (phase) {
    ReviewPhase.nominations ||
    ReviewPhase.voting => isSignedIn ? needsVote : score,
    ReviewPhase.reviews => needsReview,
    ReviewPhase.results || ReviewPhase.complete => score,
  };

  /// Whether it depends on who is asking.
  final bool isPersonal;

  /// Points at which a post is worth writing a review for.
  static const _wellLiked = 4;

  List<ReviewCandidate> sort(List<ReviewCandidate> candidates) =>
      [...candidates]..sort((a, b) {
        for (final (x, y) in switch (this) {
          needsVote => [
            (_int(a.myVote == null), _int(b.myVote == null)),
            (_int(a.post.isRead), _int(b.post.isRead)),
            (_int(a.reviewCount > 0), _int(b.reviewCount > 0)),
          ],
          needsReview => [
            (_int(_lacksReview(a)), _int(_lacksReview(b))),
            (a.myVote?.points ?? 0, b.myVote?.points ?? 0),
          ],
          score => const <(num, num)>[],
          // A vote against says more than none.
          yourVote => [
            (_int(a.myVote != null), _int(b.myVote != null)),
            (a.myVote?.points ?? 0, b.myVote?.points ?? 0),
          ],
          reviews => [(a.reviewCount, b.reviewCount)],
        }) {
          if (x != y) return y.compareTo(x);
        }
        for (final (x, y) in [
          (a.finalScore, b.finalScore),
          (a.score, b.score),
          (a.post.votes.score, b.post.votes.score),
        ]) {
          if (x != y) return y.compareTo(x);
        }
        return a.post.id.compareTo(b.post.id);
      });

  static bool _lacksReview(ReviewCandidate candidate) =>
      candidate.reviewCount == 0 && candidate.score > _wellLiked;

  static int _int(bool value) => value ? 1 : 0;
}
