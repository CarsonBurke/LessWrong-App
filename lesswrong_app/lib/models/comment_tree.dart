import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/models/comment.dart';

/// How a thread is ordered. [wire] is the site's name for the same mode.
enum CommentSort {
  magic('magic'),
  top('top'),
  newest('new'),
  oldest('old'),
  recentReplies('recentComments');

  const CommentSort(this.wire);

  final String wire;
}

/// A comment and everything said in reply to it.
class CommentNode extends Equatable {
  const CommentNode(this.comment, this.replies);

  final Comment comment;
  final List<CommentNode> replies;

  /// This comment and all its descendants, in reading order.
  Iterable<Comment> get flattened sync* {
    yield comment;
    for (final reply in replies) {
      yield* reply.flattened;
    }
  }

  int get descendantCount =>
      replies.fold(0, (sum, reply) => sum + 1 + reply.descendantCount);

  DateTime get latestActivity => flattened
      .map((comment) => comment.postedAt ?? _epoch)
      .reduce((a, b) => a.isAfter(b) ? a : b);

  @override
  List<Object?> get props => [comment, replies];
}

final _epoch = DateTime.fromMillisecondsSinceEpoch(0);

/// Arranges a flat list of [comments] into threads.
///
/// Comments whose parent is missing, because it was removed or not loaded,
/// become roots rather than disappearing. Within a parent, replies always read
/// chronologically under [CommentSort.oldest] and by the chosen order
/// otherwise.
List<CommentNode> buildCommentTree(
  Iterable<Comment> comments, {
  CommentSort sort = CommentSort.top,
  DateTime? now,
}) {
  final byId = {for (final comment in comments) comment.id: comment};
  final children = <String?, List<Comment>>{};
  for (final comment in byId.values) {
    final parent = byId.containsKey(comment.parentId) ? comment.parentId : null;
    children.putIfAbsent(parent, () => []).add(comment);
  }

  final reference = now ?? DateTime.now();
  CommentNode build(Comment comment) => CommentNode(
    comment,
    _sorted(children[comment.id], build, sort, reference),
  );

  return _sorted(children[null], build, sort, reference);
}

List<CommentNode> _sorted(
  List<Comment>? comments,
  CommentNode Function(Comment) build,
  CommentSort sort,
  DateTime now,
) {
  // Looked up by identity below: comparing nodes compares all their replies.
  final nodes = [...?comments?.map(build)];
  DateTime posted(CommentNode node) => node.comment.postedAt ?? _epoch;

  int byScore(CommentNode a, CommentNode b) {
    final byKarma = b.comment.votes.score.compareTo(a.comment.votes.score);
    return byKarma != 0 ? byKarma : posted(a).compareTo(posted(b));
  }

  switch (sort) {
    case CommentSort.top:
      nodes.sort(byScore);
    case CommentSort.newest:
      nodes.sort((a, b) => posted(b).compareTo(posted(a)));
    case CommentSort.oldest:
      nodes.sort((a, b) => posted(a).compareTo(posted(b)));
    case CommentSort.recentReplies:
      final activity = Map<CommentNode, DateTime>.identity()
        ..addEntries([
          for (final node in nodes) MapEntry(node, node.latestActivity),
        ]);
      nodes.sort((a, b) => activity[b]!.compareTo(activity[a]!));
    case CommentSort.magic:
      final weight = Map<CommentNode, double>.identity()
        ..addEntries([
          for (final node in nodes) MapEntry(node, _magic(node, now)),
        ]);
      nodes.sort((a, b) => weight[b]!.compareTo(weight[a]!));
  }
  return nodes;
}

/// Karma with a head start for fresh comments, so a good reply posted an hour
/// ago is not buried under yesterday's.
double _magic(CommentNode node, DateTime now) {
  final posted = node.comment.postedAt ?? _epoch;
  final hours = now.difference(posted).inMinutes / 60;
  final freshness = hours < 0 ? 1.0 : 1 / (1 + hours / 12);
  return node.comment.votes.score + 14 * freshness;
}
