import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/resource/resource.dart';

/// Reads the site's annual review of older posts.
class ReviewRepository {
  ReviewRepository(this._api, this._cached);

  final LessWrongApi _api;
  final CachedApi _cached;

  /// All posts still in the running at [phase], in no particular order. There
  /// are a few hundred, and having all of them means sorting and filtering are
  /// instant.
  Stream<Snapshot<List<ReviewCandidate>>> watchCandidates(
    AnnualReview review,
    ReviewPhase phase,
  ) {
    final isDecisive = phase.index >= ReviewPhase.voting.index;
    return _cached
        .watch(
          GraphqlQuery(
            r'''
query ReviewCandidates($selector: PostSelector) {
  posts(selector: $selector, limit: 600) { results { ...ReviewCandidate } }
}''',
            fragments: ReviewCandidate.fragments,
            variables: {
              'selector': {
                isDecisive ? 'reviewFinalVoting' : 'reviewVoting': {
                  'after': '${review.year}-01-01',
                  'before': '${review.year + 1}-01-01',
                  if (!isDecisive) 'reviewPhase': phase.name.toUpperCase(),
                },
              },
            },
          ),
        )
        .mapData(
          (data) =>
              data
                  .object('posts')
                  ?.objects('results')
                  .map(ReviewCandidate.fromJson)
                  .toList() ??
              const [],
        );
  }

  /// What was written for [review], latest first.
  Stream<Snapshot<List<Comment>>> watchReviews(
    AnnualReview review, {
    required int limit,
  }) => _cached.watch(_reviewsQuery(review, limit, 0)).mapData(_readReviews);

  Future<List<Comment>> fetchReviews(
    AnnualReview review, {
    required int limit,
    required int offset,
  }) async {
    final query = _reviewsQuery(review, limit, offset);
    return _readReviews(
      await _api.query(query.document, variables: query.variables),
    );
  }

  /// How [userId] voted on a post, if they did.
  Future<ReviewVote?> fetchVote(String postId, {required String userId}) async {
    final data = await _api.query(
      r'''
query MyReviewVote($postId: String!, $userId: String!) {
  reviewVotes(
    selector: {
      reviewVotesForPostAndUser: { postId: $postId, userId: $userId }
    }
    limit: 1
  ) {
    results { _id qualitativeScore }
  }
}''',
      variables: {'postId': postId, 'userId': userId},
    );
    return ReviewVote.ofScore(
      data
          .object('reviewVotes')
          ?.objects('results')
          .firstOrNull
          ?.integerOrNull('qualitativeScore'),
    );
  }

  static GraphqlQuery _reviewsQuery(
    AnnualReview review,
    int limit,
    int offset,
  ) => GraphqlQuery(
    r'''
query Reviews($year: Int, $limit: Int, $offset: Int) {
  comments(
    selector: { reviews: { reviewYear: $year, sortBy: "new" } }
    limit: $limit
    offset: $offset
  ) {
    results { ...CommentWithPost }
  }
}''',
    fragments: Comment.withPostFragments,
    variables: {'year': review.year, 'limit': limit, 'offset': offset},
  );

  static List<Comment> _readReviews(Json data) =>
      data
          .object('comments')
          ?.objects('results')
          .map(Comment.fromJson)
          .toList() ??
      const [];
}
