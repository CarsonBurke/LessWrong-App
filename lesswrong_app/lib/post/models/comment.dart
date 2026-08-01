import 'package:equatable/equatable.dart';

/// A single comment on a LessWrong post.
class Comment extends Equatable {
  const Comment({
    required this.id,
    this.postId = '',
    this.htmlContent = '',
    this.authorName = '',
    this.baseScore = 0,
    this.voteCount = 0,
    this.postedAt,
    this.parentCommentId,
  });

  /// Builds a comment from a resolved GraphQL `Comments` record.
  factory Comment.fromJson(Map<String, dynamic> json) {
    final contents = json['contents'] as Map<String, dynamic>?;
    final user = json['user'] as Map<String, dynamic>?;
    return Comment(
      id: json['_id'] as String,
      postId: json['postId'] as String? ?? '',
      htmlContent: contents?['html'] as String? ?? '',
      authorName: user?['displayName'] as String? ?? '',
      baseScore: json['baseScore'] as int? ?? 0,
      voteCount: json['voteCount'] as int? ?? 0,
      postedAt: DateTime.tryParse(json['postedAt'] as String? ?? ''),
      parentCommentId: json['parentCommentId'] as String?,
    );
  }

  final String id;
  final String postId;
  final String htmlContent;
  final String authorName;
  final int baseScore;
  final int voteCount;
  final DateTime? postedAt;

  /// The comment this one replies to, or `null` for thread roots.
  final String? parentCommentId;

  /// Whether this comment starts a thread rather than continuing one.
  bool get isTopLevel => parentCommentId == null;

  @override
  List<Object?> get props => [
    id,
    postId,
    htmlContent,
    authorName,
    baseScore,
    voteCount,
    postedAt,
    parentCommentId,
  ];
}
