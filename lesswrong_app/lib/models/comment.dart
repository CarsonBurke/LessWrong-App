import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/json.dart';
import 'package:lesswrong_app/models/post.dart';
import 'package:lesswrong_app/models/user.dart';
import 'package:lesswrong_app/models/votes.dart';

/// A comment, answer, quick take or debate response.
class Comment extends Equatable {
  const Comment({
    required this.id,
    this.postId,
    this.tagId,
    this.parentId,
    this.topLevelId,
    this.postedAt,
    this.editedAt,
    this.author,
    this.replyingTo,
    this.html = '',
    this.votes = const Votes(),
    this.replyCount = 0,
    this.isDeleted = false,
    this.deletedReason = '',
    this.isRetracted = false,
    this.isAnswer = false,
    this.isShortform = false,
    this.isDebateResponse = false,
    this.isModerator = false,
    this.isRejected = false,
    this.isDraft = false,
    this.isBookmarked = false,
    this.promotedBy,
    this.reviewYear,
    this.postTitle = '',
    this.postSlug = '',
  });

  factory Comment.fromJson(Json json) {
    final author = json.object('user');
    final post = json.object('post');
    final parent = json.object('parentComment');
    return Comment(
      id: json.string('_id'),
      postId: json.stringOrNull('postId'),
      tagId: json.stringOrNull('tagId'),
      parentId: json.stringOrNull('parentCommentId'),
      topLevelId: json.stringOrNull('topLevelCommentId'),
      postedAt: json.date('postedAt'),
      editedAt: json.date('lastEditedAt'),
      author: author == null || json.boolean('hideAuthor')
          ? null
          : UserBrief.fromJson(author),
      replyingTo: parent == null || parent.boolean('hideAuthor')
          ? null
          : parent.object('user')?.stringOrNull('displayName'),
      html: json.object('contents')?.string('html') ?? '',
      votes: Votes.fromJson(json),
      replyCount: json.integer('descendentCount'),
      isDeleted: json.boolean('deleted'),
      deletedReason: json.string('deletedReason'),
      isRetracted: json.boolean('retracted'),
      isAnswer: json.boolean('answer'),
      isShortform: json.boolean('shortform'),
      isDebateResponse: json.boolean('debateResponse'),
      isModerator:
          json.boolean('moderatorHat') && !json.boolean('hideModeratorHat'),
      isRejected: json.boolean('rejected'),
      isDraft: json.boolean('draft'),
      isBookmarked: json.boolean('isBookmarked'),
      promotedBy: json.object('promotedByUser')?.stringOrNull('displayName'),
      reviewYear: int.tryParse(json.string('reviewingForReview')),
      postTitle: post?.string('title') ?? '',
      postSlug: post?.string('slug') ?? '',
    );
  }

  /// Builds a comment from a search index hit. [html] is plain text there, so
  /// it is escaped by the search page before display.
  factory Comment.fromSearchHit(Json hit) => Comment(
    id: hit.stringOrNull('objectID') ?? hit.string('_id'),
    postId: hit.stringOrNull('postId'),
    tagId: hit.stringOrNull('tagId'),
    postedAt: hit.date('postedAt'),
    votes: Votes(score: hit.integer('baseScore')),
    postTitle: hit.stringOrNull('postTitle') ?? hit.string('tagName'),
    postSlug: hit.string('postSlug'),
    html: hit.string('body'),
    author: hit.stringOrNull('authorDisplayName') == null
        ? null
        : UserBrief(
            id: hit.string('userId'),
            displayName: hit.string('authorDisplayName'),
            slug: hit.string('authorSlug'),
          ),
  );

  static const fields =
      '''
_id postId tagId parentCommentId topLevelCommentId postedAt lastEditedAt
votingSystem ${Votes.fields}
user { ...UserBrief }
contents { _id html }
descendentCount deleted deletedReason retracted answer shortform debateResponse
moderatorHat hideModeratorHat hideAuthor rejected draft isBookmarked
promotedByUser { _id displayName } reviewingForReview
''';

  /// Everything `...CommentFields` needs in a document.
  static const Set<String> fragments = {
    UserBrief.fragment,
    'fragment CommentFields on Comment { $fields }',
  };

  /// Everything `...CommentReplying` needs in a document. Also says who is
  /// answered, for where a comment is seen apart from its thread.
  static const Set<String> replyingFragments = {
    UserBrief.fragment,
    '''
fragment CommentReplying on Comment {
  $fields
  parentComment { _id hideAuthor user { _id displayName } }
}
''',
  };

  /// Everything `...CommentWithPost` needs in a document. Also names the post,
  /// for lists that mix comments from many posts.
  static const Set<String> withPostFragments = {
    UserBrief.fragment,
    '''
fragment CommentWithPost on Comment {
  $fields
  post { _id title slug }
  tag { _id name slug }
}
''',
  };

  final String id;
  final String? postId;
  final String? tagId;
  final String? parentId;
  final String? topLevelId;
  final DateTime? postedAt;
  final DateTime? editedAt;
  final UserBrief? author;

  /// Who wrote the comment this answers, where that was asked for.
  final String? replyingTo;
  final String html;
  final Votes votes;
  final int replyCount;
  final bool isDeleted;
  final String deletedReason;
  final bool isRetracted;
  final bool isAnswer;
  final bool isShortform;
  final bool isDebateResponse;
  final bool isModerator;
  final bool isRejected;
  final bool isDraft;
  final bool isBookmarked;
  final String? promotedBy;

  /// Set on a review for the site's yearly review of older posts.
  final int? reviewYear;
  final String postTitle;
  final String postSlug;

  /// Whether it was changed after people had time to read it. The site draws
  /// the line at the same hour.
  bool get isEdited {
    final (posted, edited) = (postedAt, editedAt);
    return posted != null &&
        edited != null &&
        edited.difference(posted) > const Duration(hours: 1);
  }

  /// In-app location of the post, scrolled to this comment.
  String get location => postId == null
      ? '/comments/$id'
      : '${Post(id: postId!, slug: postSlug).location}?commentId=$id';

  Comment copyWith({
    String? html,
    DateTime? editedAt,
    bool? isRetracted,
    bool? isDeleted,
    bool? isBookmarked,
  }) => Comment(
    id: id,
    postId: postId,
    tagId: tagId,
    parentId: parentId,
    topLevelId: topLevelId,
    postedAt: postedAt,
    editedAt: editedAt ?? this.editedAt,
    author: author,
    replyingTo: replyingTo,
    html: html ?? this.html,
    votes: votes,
    replyCount: replyCount,
    isDeleted: isDeleted ?? this.isDeleted,
    deletedReason: deletedReason,
    isRetracted: isRetracted ?? this.isRetracted,
    isAnswer: isAnswer,
    isShortform: isShortform,
    isDebateResponse: isDebateResponse,
    isModerator: isModerator,
    isRejected: isRejected,
    isDraft: isDraft,
    isBookmarked: isBookmarked ?? this.isBookmarked,
    promotedBy: promotedBy,
    reviewYear: reviewYear,
    postTitle: postTitle,
    postSlug: postSlug,
  );

  @override
  List<Object?> get props => [
    id,
    postId,
    tagId,
    parentId,
    topLevelId,
    postedAt,
    editedAt,
    author,
    replyingTo,
    html,
    votes,
    replyCount,
    isDeleted,
    deletedReason,
    isRetracted,
    isAnswer,
    isShortform,
    isDebateResponse,
    isModerator,
    isRejected,
    isDraft,
    isBookmarked,
    promotedBy,
    reviewYear,
    postTitle,
    postSlug,
  ];
}
