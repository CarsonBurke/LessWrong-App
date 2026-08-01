import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/post/models/comment.dart';

/// A [Comment] positioned within its reply thread.
class ThreadedComment extends Equatable {
  const ThreadedComment({
    required this.comment,
    required this.depth,
    required this.descendantCount,
  });

  final Comment comment;

  /// How many replies deep this comment sits. Thread roots are at `0`.
  final int depth;

  /// Number of replies below this comment, at any depth.
  final int descendantCount;

  /// Whether this comment has replies that collapsing would hide.
  bool get hasReplies => descendantCount > 0;

  @override
  List<Object?> get props => [comment, depth, descendantCount];
}

/// Arranges a flat list of [comments] into depth-first thread order.
///
/// The result stays flat so it can still be rendered lazily by a sliver; each
/// entry simply carries the depth it should be indented to.
///
/// Because comments are paginated, a reply can arrive before its parent does.
/// Such orphans are promoted to thread roots rather than dropped, and the
/// input order — highest scoring first, as the API returns it — is preserved
/// among siblings.
List<ThreadedComment> buildCommentThreads(List<Comment> comments) {
  final byId = {for (final comment in comments) comment.id: comment};
  final childrenOf = <String, List<Comment>>{};
  final roots = <Comment>[];

  for (final comment in comments) {
    final parentId = comment.parentCommentId;
    if (parentId == null || !byId.containsKey(parentId)) {
      roots.add(comment);
    } else {
      (childrenOf[parentId] ??= <Comment>[]).add(comment);
    }
  }

  final threads = <ThreadedComment>[];
  final visited = <String>{};

  int visit(Comment comment, int depth) {
    if (!visited.add(comment.id)) return 0;

    final index = threads.length;
    threads.add(
      ThreadedComment(comment: comment, depth: depth, descendantCount: 0),
    );

    var descendants = 0;
    for (final child in childrenOf[comment.id] ?? const <Comment>[]) {
      descendants += visit(child, depth + 1) + 1;
    }

    threads[index] = ThreadedComment(
      comment: comment,
      depth: depth,
      descendantCount: descendants,
    );
    return descendants;
  }

  for (final root in roots) {
    visit(root, 0);
  }

  // Defensive: a malformed parent cycle would leave comments unvisited.
  // Surface them as roots instead of silently dropping them.
  for (final comment in comments) {
    if (!visited.contains(comment.id)) {
      visit(comment, 0);
    }
  }

  return threads;
}
