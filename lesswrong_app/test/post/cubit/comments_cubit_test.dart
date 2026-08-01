// Tests state the values they assert on, even when those match an API
// default, because verify() needs the exact argument list.
// ignore_for_file: avoid_redundant_argument_values

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/post/cubit/comments_cubit.dart';
import 'package:lesswrong_app/post/cubit/comments_state.dart';
import 'package:lesswrong_app/post/models/models.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';
import 'package:lesswrong_app/post/repository/post_repository_exception.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

class MockPostRepository extends Mock implements PostRepository {}

void main() {
  group('CommentsCubit', () {
    late PostRepository repository;

    final firstPage = CommentsPage(
      items: [buildComment(id: 'c1')],
      totalCount: 2,
    );
    final secondPage = CommentsPage(
      items: [buildComment(id: 'c2', parentCommentId: 'c1')],
      totalCount: 2,
    );
    final failure = NetworkException('offline', StackTrace.current);

    CommentsCubit buildCubit() => CommentsCubit(
      repository: repository,
      postId: 'p1',
      pageSize: 1,
    );

    setUp(() {
      repository = MockPostRepository();
    });

    blocTest<CommentsCubit, CommentsState>(
      'emits loading then success',
      setUp: () {
        when(
          () => repository.fetchComments(
            postId: any(named: 'postId'),
            limit: any(named: 'limit'),
            offset: any(named: 'offset'),
          ),
        ).thenAnswer((_) async => firstPage);
      },
      build: buildCubit,
      act: (cubit) => cubit.fetchComments(),
      expect: () => [
        const CommentsState(status: CommentsStatus.loading),
        CommentsState(
          status: CommentsStatus.success,
          comments: firstPage.items,
          totalCount: 2,
        ),
      ],
      verify: (_) {
        verify(
          () => repository.fetchComments(
            postId: 'p1',
            limit: 1,
            offset: 0,
          ),
        ).called(1);
      },
    );

    blocTest<CommentsCubit, CommentsState>(
      'appends the next page from the current offset',
      setUp: () {
        when(
          () => repository.fetchComments(
            postId: any(named: 'postId'),
            limit: any(named: 'limit'),
            offset: any(named: 'offset'),
          ),
        ).thenAnswer((_) async => secondPage);
      },
      build: buildCubit,
      seed: () => CommentsState(
        status: CommentsStatus.success,
        comments: firstPage.items,
        totalCount: 2,
      ),
      act: (cubit) => cubit.fetchMore(),
      skip: 1,
      expect: () => [
        CommentsState(
          status: CommentsStatus.success,
          comments: [...firstPage.items, ...secondPage.items],
          totalCount: 2,
        ),
      ],
      verify: (_) {
        verify(
          () => repository.fetchComments(
            postId: 'p1',
            limit: 1,
            offset: 1,
          ),
        ).called(1);
      },
    );

    blocTest<CommentsCubit, CommentsState>(
      'does nothing once every comment is loaded',
      build: buildCubit,
      seed: () => CommentsState(
        status: CommentsStatus.success,
        comments: firstPage.items,
        totalCount: 1,
      ),
      act: (cubit) => cubit.fetchMore(),
      expect: () => <CommentsState>[],
    );

    blocTest<CommentsCubit, CommentsState>(
      'emits failure when the first page fails',
      setUp: () {
        when(
          () => repository.fetchComments(
            postId: any(named: 'postId'),
            limit: any(named: 'limit'),
            offset: any(named: 'offset'),
          ),
        ).thenThrow(failure);
      },
      build: buildCubit,
      act: (cubit) => cubit.fetchComments(),
      expect: () => [
        const CommentsState(status: CommentsStatus.loading),
        CommentsState(status: CommentsStatus.failure, error: failure),
      ],
    );
  });

  group('CommentsState', () {
    test('threads replies under their parent', () {
      final state = CommentsState(
        comments: [
          buildComment(id: 'root'),
          buildComment(id: 'reply', parentCommentId: 'root'),
        ],
      );

      expect(state.threads.map((t) => t.depth), [0, 1]);
    });

    test('reports more comments while short of the total', () {
      final state = CommentsState(
        comments: [buildComment()],
        totalCount: 5,
      );

      expect(state.hasMore, isTrue);
    });
  });
}
