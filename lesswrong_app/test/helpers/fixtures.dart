import 'package:lesswrong_app/post/models/models.dart';

/// Builds a [Post] with sensible defaults so tests only state what matters.
Post buildPost({
  String id = 'post-1',
  String slug = 'a-post',
  String title = 'Sample post',
  DateTime? postedAt,
  int baseScore = 42,
  int voteCount = 7,
  int commentCount = 3,
  int wordCount = 500,
  String authorName = 'Author',
  String htmlContent = '<p>Body</p>',
}) {
  return Post(
    id: id,
    slug: slug,
    title: title,
    postedAt: postedAt,
    baseScore: baseScore,
    voteCount: voteCount,
    commentCount: commentCount,
    wordCount: wordCount,
    authorName: authorName,
    htmlContent: htmlContent,
  );
}

/// Builds a [Comment] with sensible defaults.
Comment buildComment({
  String id = 'comment-1',
  String postId = 'post-1',
  String htmlContent = '<p>A comment</p>',
  String authorName = 'Commenter',
  int baseScore = 5,
  DateTime? postedAt,
  String? parentCommentId,
}) {
  return Comment(
    id: id,
    postId: postId,
    htmlContent: htmlContent,
    authorName: authorName,
    baseScore: baseScore,
    postedAt: postedAt,
    parentCommentId: parentCommentId,
  );
}
