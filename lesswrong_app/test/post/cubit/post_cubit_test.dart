import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/post/cubit/post_cubit.dart';
import 'package:lesswrong_app/post/cubit/post_state.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';
import 'package:lesswrong_app/post/repository/post_repository_exception.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

class MockPostRepository extends Mock implements PostRepository {}

void main() {
  group('PostCubit', () {
    late PostRepository repository;

    final post = buildPost(id: 'p1');
    final failure = ServerException(500, 'HTTP 500', StackTrace.current);

    setUp(() {
      repository = MockPostRepository();
    });

    test('starts in the initial state', () {
      expect(
        PostCubit(repository: repository).state,
        const PostState(),
      );
    });

    test('starts with cached content when an initial post is supplied', () {
      expect(
        PostCubit(repository: repository, initialPost: post).state,
        PostState(status: PostStatus.success, post: post),
      );
    });

    blocTest<PostCubit, PostState>(
      'emits loading then success',
      setUp: () {
        when(() => repository.fetchPost(any())).thenAnswer((_) async => post);
      },
      build: () => PostCubit(repository: repository),
      act: (cubit) => cubit.fetchPost('p1'),
      expect: () => [
        const PostState(status: PostStatus.loading),
        PostState(status: PostStatus.success, post: post),
      ],
      verify: (_) => verify(() => repository.fetchPost('p1')).called(1),
    );

    blocTest<PostCubit, PostState>(
      'emits failure with the typed error',
      setUp: () {
        when(() => repository.fetchPost(any())).thenThrow(failure);
      },
      build: () => PostCubit(repository: repository),
      act: (cubit) => cubit.fetchPost('p1'),
      expect: () => [
        const PostState(status: PostStatus.loading),
        PostState(status: PostStatus.failure, error: failure),
      ],
    );

    blocTest<PostCubit, PostState>(
      'clears a previous error when retrying',
      setUp: () {
        when(() => repository.fetchPost(any())).thenAnswer((_) async => post);
      },
      build: () => PostCubit(repository: repository),
      seed: () => PostState(status: PostStatus.failure, error: failure),
      act: (cubit) => cubit.fetchPost('p1'),
      expect: () => [
        const PostState(status: PostStatus.loading),
        PostState(status: PostStatus.success, post: post),
      ],
    );
  });
}
