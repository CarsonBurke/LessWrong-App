import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/comment/cubit/comment_thread_cubit.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/resource/resource.dart';

void main() {
  final start = DateTime.utc(2026);
  Comment comment(
    String id, {
    String? parent,
    int score = 0,
    int hour = 0,
    bool isAnswer = false,
    String author = 'a',
  }) => Comment(
    id: id,
    parentId: parent,
    isAnswer: isAnswer,
    votes: Votes(score: score),
    author: UserBrief(id: author, displayName: author, slug: author),
    postedAt: start.add(Duration(hours: hour)),
  );

  Future<CommentThreadCubit> thread(
    List<Comment> comments, {
    String? focusedId,
  }) async {
    final cubit = CommentThreadCubit(
      () => Stream.value(Snapshot(comments)),
      focusedId: focusedId,
      userId: 'me',
    );
    await cubit.load();
    return cubit;
  }

  List<String> shown(CommentThreadCubit cubit) => [
    for (final entry in cubit.state.entries)
      switch (entry) {
        ThreadComment(:final comment, :final depth) =>
          '${'-' * depth}${comment.id}',
        ThreadSection(:final isAnswers) => isAnswers ? '[answers]' : '[rest]',
      },
  ];

  final comments = [
    comment('a', score: 9),
    comment('b', parent: 'a', hour: 1),
    comment('c', parent: 'b', hour: 2, author: 'me'),
    comment('low', score: -9),
    comment('reply', parent: 'low', hour: 3),
  ];

  test('hides what the community buried, unless a link leads there', () async {
    expect(shown(await thread(comments)), ['a', '-b', '--c', 'low']);
    expect(shown(await thread(comments, focusedId: 'reply')), [
      'a',
      '-b',
      '--c',
      'low',
      '-reply',
    ]);
  });

  test('collapses and opens', () async {
    final cubit = await thread(comments)
      ..toggle('a');
    expect(shown(cubit), ['a', 'low']);
    expect((cubit.state.entries.first as ThreadComment).hiddenCount, 2);
    expect(cubit.state.count, 5);

    cubit.reveal('c');
    expect(shown(cubit), ['a', '-b', '--c', 'low']);
    expect(cubit.state.focusedId, 'c');

    cubit.setAllCollapsed(isCollapsed: false);
    expect(cubit.state.entries, hasLength(5));
  });

  test('marks what is new, except what the reader wrote', () async {
    final cubit = await thread(comments)
      ..markNewSince(start.add(const Duration(minutes: 30)));
    expect(cubit.state.newCount, 1);
  });

  test('shows a new reply below its parent, even if that was closed', () async {
    final cubit = await thread(comments)
      ..toggle('a')
      ..put(comment('mine', parent: 'a', hour: 9));
    expect(shown(cubit), ['a', '-b', '--c', '-mine', 'low']);
    cubit.put(comment('mine', parent: 'a', score: 50, hour: 9));
    expect(shown(cubit), ['a', '-mine', '-b', '--c', 'low']);
  });

  test('answers to a question come first', () async {
    final cubit = await thread([
      comment('comment', score: 50),
      comment('answer', isAnswer: true),
    ]);
    expect(shown(cubit), ['[answers]', 'answer', '[rest]', 'comment']);
  });
}
