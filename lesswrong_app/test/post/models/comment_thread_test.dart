import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/post/models/models.dart';

import '../../helpers/helpers.dart';

void main() {
  group('buildCommentThreads', () {
    test('returns an empty list for no comments', () {
      expect(buildCommentThreads(const []), isEmpty);
    });

    test('keeps unrelated comments flat and in order', () {
      final threads = buildCommentThreads([
        buildComment(id: 'a'),
        buildComment(id: 'b'),
      ]);

      expect(threads.map((t) => t.comment.id), ['a', 'b']);
      expect(threads.map((t) => t.depth), [0, 0]);
      expect(threads.every((t) => t.hasReplies), isFalse);
    });

    test('nests replies depth-first under their parent', () {
      final threads = buildCommentThreads([
        buildComment(id: 'root'),
        buildComment(id: 'sibling'),
        buildComment(id: 'reply', parentCommentId: 'root'),
        buildComment(id: 'nested', parentCommentId: 'reply'),
      ]);

      expect(threads.map((t) => t.comment.id), [
        'root',
        'reply',
        'nested',
        'sibling',
      ]);
      expect(threads.map((t) => t.depth), [0, 1, 2, 0]);
    });

    test('counts every descendant, not just direct replies', () {
      final threads = buildCommentThreads([
        buildComment(id: 'root'),
        buildComment(id: 'reply', parentCommentId: 'root'),
        buildComment(id: 'nested', parentCommentId: 'reply'),
      ]);

      expect(threads[0].descendantCount, 2);
      expect(threads[1].descendantCount, 1);
      expect(threads[2].descendantCount, 0);
      expect(threads[2].hasReplies, isFalse);
    });

    test('promotes replies whose parent has not been paged in yet', () {
      final threads = buildCommentThreads([
        buildComment(id: 'orphan', parentCommentId: 'not-loaded'),
      ]);

      expect(threads, hasLength(1));
      expect(threads.single.depth, 0);
    });

    test('preserves sibling order as returned by the API', () {
      final threads = buildCommentThreads([
        buildComment(id: 'root'),
        buildComment(id: 'first', parentCommentId: 'root'),
        buildComment(id: 'second', parentCommentId: 'root'),
      ]);

      expect(threads.map((t) => t.comment.id), ['root', 'first', 'second']);
    });

    test('does not drop or loop on a malformed parent cycle', () {
      final threads = buildCommentThreads([
        buildComment(id: 'a', parentCommentId: 'b'),
        buildComment(id: 'b', parentCommentId: 'a'),
      ]);

      expect(threads.map((t) => t.comment.id), containsAll(['a', 'b']));
      expect(threads, hasLength(2));
    });
  });
}
