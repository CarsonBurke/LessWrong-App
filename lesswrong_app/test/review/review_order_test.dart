import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/review/review_order.dart';

void main() {
  ReviewCandidate candidate(
    String id, {
    bool isRead = false,
    int reviews = 0,
    double score = 0,
    ReviewVote? vote,
  }) => ReviewCandidate(
    post: Post(id: id, title: id, slug: id, isRead: isRead),
    reviewCount: reviews,
    score: score,
    myVote: vote,
  );

  List<String> sorted(ReviewOrder order, List<ReviewCandidate> candidates) => [
    for (final candidate in order.sort(candidates)) candidate.post.id,
  ];

  test('puts posts the user can judge first', () {
    expect(
      sorted(ReviewOrder.needsVote, [
        candidate('voted', isRead: true, vote: ReviewVote.good, score: 99),
        candidate('unread', score: 50),
        candidate('read', isRead: true, score: 1),
        candidate('reviewed', isRead: true, reviews: 1),
      ]),
      ['reviewed', 'read', 'unread', 'voted'],
    );
  });

  test('puts liked posts nobody wrote about first', () {
    expect(
      sorted(ReviewOrder.needsReview, [
        candidate('reviewed', reviews: 2, score: 50),
        candidate('minor', score: 2),
        candidate('liked', score: 10),
        candidate('mine', score: 6, vote: ReviewVote.important),
      ]),
      ['mine', 'liked', 'reviewed', 'minor'],
    );
  });

  test('puts votes against above posts without a vote', () {
    expect(
      sorted(ReviewOrder.yourVote, [
        candidate('none', score: 9),
        candidate('against', vote: ReviewVote.bad),
        candidate('for', vote: ReviewVote.good),
      ]),
      ['for', 'against', 'none'],
    );
  });
}
