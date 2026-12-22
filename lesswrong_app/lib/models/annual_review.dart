import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/json.dart';
import 'package:lesswrong_app/models/post.dart';
import 'package:lesswrong_app/models/user.dart';

/// The stages of an annual review, in order.
enum ReviewPhase {
  /// Anyone's vote is enough for a post to be considered.
  nominations,

  /// Posts with support are written about, so that they can be judged.
  reviews,

  /// The votes that decide.
  voting,

  /// Votes are being counted.
  results,

  complete,
}

/// The site's yearly look back at which posts held up.
///
/// [year] is the one the posts are from. The review of it starts in December
/// of the next, so that there has been time to find out.
class AnnualReview extends Equatable {
  const AnnualReview(this.year);

  /// The review that was started most recently.
  factory AnnualReview.latest(DateTime now) {
    final thisYear = now.toUtc().year;
    final review = AnnualReview(thisYear - 1);
    return now.isBefore(review._start) ? AnnualReview(thisYear - 2) : review;
  }

  /// The first review to work as they do now, with votes for all.
  static const firstYear = 2020;

  /// Points to spend on votes. Whoever spends more has every vote count for
  /// less.
  static const budget = 500;

  final int year;

  String get location => '/review/$year';

  DateTime get _start => _day(year + 1, 12, 1);
  DateTime get _nominationsEnd => _day(year + 1, 12, 16);
  DateTime get _reviewsEnd => _day(year + 2, 1, 21);
  DateTime get _votingEnd => _day(year + 2, 2, 6);
  DateTime get _resultsEnd => _day(year + 2, 2, 10);

  /// The site changes phase at midnight in Berkeley.
  static DateTime _day(int year, int month, int day) =>
      DateTime.utc(year, month, day, 8);

  /// The phase it is in, once it has started.
  ReviewPhase phaseAt(DateTime now) => switch (now) {
    _ when now.isBefore(_nominationsEnd) => ReviewPhase.nominations,
    _ when now.isBefore(_reviewsEnd) => ReviewPhase.reviews,
    _ when now.isBefore(_votingEnd) => ReviewPhase.voting,
    _ when now.isBefore(_resultsEnd) => ReviewPhase.results,
    _ => ReviewPhase.complete,
  };

  /// When [phase] ends, or `null` if it does not.
  DateTime? endOf(ReviewPhase phase) => switch (phase) {
    ReviewPhase.nominations => _nominationsEnd,
    ReviewPhase.reviews => _reviewsEnd,
    ReviewPhase.voting => _votingEnd,
    ReviewPhase.results => _resultsEnd,
    ReviewPhase.complete => null,
  };

  bool acceptsVotesAt(DateTime now) =>
      !now.isBefore(_start) && now.isBefore(_votingEnd);

  bool includes(Post post) =>
      post.postedAt?.toUtc().year == year && !post.isShortform && !post.isDraft;

  /// Whether [post] can be voted on by an account from [joined].
  bool canVoteOn(
    Post post, {
    required String userId,
    required DateTime? joined,
    required DateTime now,
  }) =>
      acceptsVotesAt(now) &&
      includes(post) &&
      joined != null &&
      !joined.isAfter(DateTime.utc(year)) &&
      ![post.author, ...post.coauthors].any((author) => author?.id == userId);

  @override
  List<Object?> get props => [year];
}

/// A judgement of how much a post mattered. A stronger one costs more, and
/// disproportionately so.
enum ReviewVote {
  veryHarmful(-9, 45),
  harmful(-4, 10),
  bad(-1, 1),
  neutral(0, 0),
  good(1, 1),
  important(4, 10),
  veryImportant(9, 45);

  const ReviewVote(this.points, this.cost);

  /// How much it counts for.
  final int points;

  /// What it takes from [AnnualReview.budget].
  final int cost;

  /// The site numbers them from one, with zero for a vote not made.
  int get score => index + 1;

  static ReviewVote? ofScore(int? score) =>
      score == null || score < 1 || score > values.length
      ? null
      : values[score - 1];
}

/// A post under review.
class ReviewCandidate extends Equatable {
  const ReviewCandidate({
    required this.post,
    this.reviewCount = 0,
    this.supporterCount = 0,
    this.score = 0,
    this.finalScore = 0,
    this.myVote,
  });

  factory ReviewCandidate.fromJson(Json json) => ReviewCandidate(
    post: Post.fromJson(json),
    reviewCount: json.integer('reviewCount'),
    supporterCount: json.integer('positiveReviewVoteCount'),
    score: json.doubleOrNull('reviewVoteScoreHighKarma') ?? 0,
    finalScore: json.doubleOrNull('finalReviewVoteScoreHighKarma') ?? 0,
    myVote: ReviewVote.ofScore(
      json.object('currentUserReviewVote')?.integerOrNull('qualitativeScore'),
    ),
  );

  /// Everything `...ReviewCandidate` needs in a document. Less of the post
  /// than other lists have, since this one comes in a single piece.
  static const Set<String> fragments = {
    UserBrief.fragment,
    '''
fragment ReviewCandidate on Post {
  _id slug title postedAt baseScore commentCount readTimeMinutes isRead
  isBookmarked frontpageDate hideAuthor lastVisitedAt lastCommentedAt
  user { ...UserBrief }
  coauthors { ...UserBrief }
  tags { _id name slug core }
  reviewCount positiveReviewVoteCount
  reviewVoteScoreHighKarma finalReviewVoteScoreHighKarma
  currentUserReviewVote { _id qualitativeScore }
}
''',
  };

  final Post post;
  final int reviewCount;

  /// How many voted for it.
  final int supporterCount;

  /// The preliminary total.
  final double score;

  /// The total that decided, once there is one.
  final double finalScore;
  final ReviewVote? myVote;

  @override
  List<Object?> get props => [
    post,
    reviewCount,
    supporterCount,
    score,
    finalScore,
    myVote,
  ];
}
