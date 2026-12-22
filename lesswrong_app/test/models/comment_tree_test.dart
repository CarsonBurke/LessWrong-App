import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/models/models.dart';

void main() {
  final start = DateTime.utc(2026);
  Comment comment(String id, {String? parent, int score = 0, int hour = 0}) =>
      Comment(
        id: id,
        parentId: parent,
        votes: Votes(score: score),
        postedAt: start.add(Duration(hours: hour)),
      );
  final comments = [
    comment('old', score: 5),
    comment('reply', parent: 'old', hour: 30),
    comment('best', score: 20, hour: 1),
    comment('fresh', score: 1, hour: 29),
    comment('orphan', parent: 'deleted', score: 3, hour: 2),
  ];

  List<String> order(CommentSort sort) => [
    for (final node in buildCommentTree(
      comments,
      sort: sort,
      now: start.add(const Duration(hours: 30)),
    ))
      node.comment.id,
  ];

  test('orders threads every way the site does', () {
    expect(order(CommentSort.top), ['best', 'old', 'orphan', 'fresh']);
    expect(order(CommentSort.newest), ['fresh', 'orphan', 'best', 'old']);
    expect(order(CommentSort.oldest), ['old', 'best', 'orphan', 'fresh']);
    expect(order(CommentSort.recentReplies).first, 'old');
    expect(order(CommentSort.magic), ['best', 'fresh', 'old', 'orphan']);
  });

  test('keeps replies with their parents', () {
    final old = buildCommentTree(comments)[1];
    expect(old.descendantCount, 1);
    expect(old.flattened.map((comment) => comment.id), ['old', 'reply']);
  });
}
