import 'dart:async';

// Tests state the values they assert on, even when those match a
// fixture or API default, and verify() needs the exact argument list.
// ignore_for_file: avoid_redundant_argument_values

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/post/cubit/posts_list_cubit.dart';
import 'package:lesswrong_app/post/cubit/posts_list_state.dart';
import 'package:lesswrong_app/post/models/models.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';
import 'package:lesswrong_app/post/repository/post_repository_exception.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

class MockPostRepository extends Mock implements PostRepository {}

void main() {
  group('PostsListCubit', () {
    late PostRepository repository;

    final firstPage = PostsPage(
      items: [
        buildPost(id: '1'),
        buildPost(id: '2'),
      ],
      totalCount: 4,
    );
    final secondPage = PostsPage(
      items: [
        buildPost(id: '3'),
        buildPost(id: '4'),
      ],
      totalCount: 4,
    );
    final failure = NetworkException('offline', StackTrace.current);

    PostsListCubit buildCubit() =>
        PostsListCubit(repository: repository, pageSize: 2);

    setUp(() {
      repository = MockPostRepository();
    });

    test('starts in the initial state', () {
      expect(buildCubit().state, const PostsListState());
    });

    group('fetchPosts', () {
      blocTest<PostsListCubit, PostsListState>(
        'emits loading then success',
        setUp: () {
          when(
            () => repository.fetchPosts(
              limit: any(named: 'limit'),
              offset: any(named: 'offset'),
              view: any(named: 'view'),
            ),
          ).thenAnswer((_) async => firstPage);
        },
        build: buildCubit,
        act: (cubit) => cubit.fetchPosts(),
        expect: () => [
          const PostsListState(status: PostsListStatus.loading),
          PostsListState(
            status: PostsListStatus.success,
            posts: firstPage.items,
            totalCount: 4,
          ),
        ],
      );

      blocTest<PostsListCubit, PostsListState>(
        'emits failure when nothing is loaded yet',
        setUp: () {
          when(
            () => repository.fetchPosts(
              limit: any(named: 'limit'),
              offset: any(named: 'offset'),
              view: any(named: 'view'),
            ),
          ).thenThrow(failure);
        },
        build: buildCubit,
        act: (cubit) => cubit.fetchPosts(),
        expect: () => [
          const PostsListState(status: PostsListStatus.loading),
          PostsListState(status: PostsListStatus.failure, error: failure),
        ],
      );
    });

    group('refresh', () {
      blocTest<PostsListCubit, PostsListState>(
        'replaces the list without showing a loading state',
        setUp: () {
          when(
            () => repository.fetchPosts(
              limit: any(named: 'limit'),
              offset: any(named: 'offset'),
              view: any(named: 'view'),
            ),
          ).thenAnswer((_) async => secondPage);
        },
        build: buildCubit,
        seed: () => PostsListState(
          status: PostsListStatus.success,
          posts: firstPage.items,
          totalCount: 4,
        ),
        act: (cubit) => cubit.refresh(),
        expect: () => [
          PostsListState(
            status: PostsListStatus.success,
            posts: secondPage.items,
            totalCount: 4,
          ),
        ],
      );

      blocTest<PostsListCubit, PostsListState>(
        'keeps loaded posts on screen when it fails',
        setUp: () {
          when(
            () => repository.fetchPosts(
              limit: any(named: 'limit'),
              offset: any(named: 'offset'),
              view: any(named: 'view'),
            ),
          ).thenThrow(failure);
        },
        build: buildCubit,
        seed: () => PostsListState(
          status: PostsListStatus.success,
          posts: firstPage.items,
          totalCount: 4,
        ),
        act: (cubit) => cubit.refresh(),
        expect: () => [
          PostsListState(
            status: PostsListStatus.success,
            posts: firstPage.items,
            totalCount: 4,
            error: failure,
          ),
        ],
      );
    });

    group('fetchMore', () {
      blocTest<PostsListCubit, PostsListState>(
        'appends the next page',
        setUp: () {
          when(
            () => repository.fetchPosts(
              limit: any(named: 'limit'),
              offset: any(named: 'offset'),
              view: any(named: 'view'),
            ),
          ).thenAnswer((_) async => secondPage);
        },
        build: buildCubit,
        seed: () => PostsListState(
          status: PostsListStatus.success,
          posts: firstPage.items,
          totalCount: 4,
        ),
        act: (cubit) => cubit.fetchMore(),
        expect: () => [
          PostsListState(
            status: PostsListStatus.success,
            posts: firstPage.items,
            totalCount: 4,
            isLoadingMore: true,
          ),
          PostsListState(
            status: PostsListStatus.success,
            posts: [...firstPage.items, ...secondPage.items],
            totalCount: 4,
          ),
        ],
        verify: (_) {
          verify(
            () => repository.fetchPosts(limit: 2, offset: 2, view: null),
          ).called(1);
        },
      );

      blocTest<PostsListCubit, PostsListState>(
        'does nothing once every post has been loaded',
        build: buildCubit,
        seed: () => PostsListState(
          status: PostsListStatus.success,
          posts: firstPage.items,
          totalCount: 2,
        ),
        act: (cubit) => cubit.fetchMore(),
        expect: () => <PostsListState>[],
        verify: (_) => verifyNever(
          () => repository.fetchPosts(
            limit: any(named: 'limit'),
            offset: any(named: 'offset'),
            view: any(named: 'view'),
          ),
        ),
      );

      blocTest<PostsListCubit, PostsListState>(
        'reports a failure without discarding what is loaded',
        setUp: () {
          when(
            () => repository.fetchPosts(
              limit: any(named: 'limit'),
              offset: any(named: 'offset'),
              view: any(named: 'view'),
            ),
          ).thenThrow(failure);
        },
        build: buildCubit,
        seed: () => PostsListState(
          status: PostsListStatus.success,
          posts: firstPage.items,
          totalCount: 4,
        ),
        act: (cubit) => cubit.fetchMore(),
        skip: 1,
        expect: () => [
          PostsListState(
            status: PostsListStatus.success,
            posts: firstPage.items,
            totalCount: 4,
            error: failure,
          ),
        ],
      );
    });

    group('search', () {
      blocTest<PostsListCubit, PostsListState>(
        'queries the search index instead of the feed',
        setUp: () {
          when(
            () => repository.searchPosts(
              query: any(named: 'query'),
              limit: any(named: 'limit'),
              page: any(named: 'page'),
            ),
          ).thenAnswer((_) async => firstPage);
        },
        build: buildCubit,
        act: (cubit) => cubit.search('alignment'),
        verify: (_) {
          verify(
            () => repository.searchPosts(
              query: 'alignment',
              limit: 2,
              page: 0,
            ),
          ).called(1);
          verifyNever(
            () => repository.fetchPosts(
              limit: any(named: 'limit'),
              offset: any(named: 'offset'),
              view: any(named: 'view'),
            ),
          );
        },
      );

      blocTest<PostsListCubit, PostsListState>(
        'pages through search results by page index',
        setUp: () {
          when(
            () => repository.searchPosts(
              query: any(named: 'query'),
              limit: any(named: 'limit'),
              page: any(named: 'page'),
            ),
          ).thenAnswer((_) async => secondPage);
        },
        build: buildCubit,
        seed: () => PostsListState(
          status: PostsListStatus.success,
          posts: firstPage.items,
          totalCount: 4,
          searchQuery: 'alignment',
        ),
        act: (cubit) => cubit.fetchMore(),
        verify: (_) {
          verify(
            () => repository.searchPosts(
              query: 'alignment',
              limit: 2,
              page: 1,
            ),
          ).called(1);
        },
      );

      blocTest<PostsListCubit, PostsListState>(
        'ignores a repeated query',
        build: buildCubit,
        seed: () => const PostsListState(searchQuery: 'alignment'),
        act: (cubit) => cubit.search('alignment'),
        expect: () => <PostsListState>[],
      );

      blocTest<PostsListCubit, PostsListState>(
        'clearSearch returns to the feed',
        setUp: () {
          when(
            () => repository.fetchPosts(
              limit: any(named: 'limit'),
              offset: any(named: 'offset'),
              view: any(named: 'view'),
            ),
          ).thenAnswer((_) async => firstPage);
        },
        build: buildCubit,
        seed: () => const PostsListState(searchQuery: 'alignment'),
        act: (cubit) => cubit.clearSearch(),
        verify: (_) {
          verify(
            () => repository.fetchPosts(limit: 2, offset: 0, view: null),
          ).called(1);
        },
      );
    });

    group('setView', () {
      blocTest<PostsListCubit, PostsListState>(
        'clears the list and requests the new feed term',
        setUp: () {
          when(
            () => repository.fetchPosts(
              limit: any(named: 'limit'),
              offset: any(named: 'offset'),
              view: any(named: 'view'),
            ),
          ).thenAnswer((_) async => firstPage);
        },
        build: buildCubit,
        seed: () => PostsListState(
          status: PostsListStatus.success,
          posts: firstPage.items,
          totalCount: 4,
        ),
        act: (cubit) => cubit.setView(PostsView.curated),
        verify: (_) {
          verify(
            () => repository.fetchPosts(
              limit: 2,
              offset: 0,
              view: 'curated',
            ),
          ).called(1);
        },
      );

      blocTest<PostsListCubit, PostsListState>(
        'ignores a tap on the tab that is already active',
        build: buildCubit,
        act: (cubit) => cubit.setView(PostsView.enriched),
        expect: () => <PostsListState>[],
      );

      test('drops a response from the previously selected feed', () async {
        final enriched = Completer<PostsPage>();
        final curated = Completer<PostsPage>();
        final enrichedPage = PostsPage(
          items: [buildPost(id: 'enriched')],
          totalCount: 1,
        );
        final curatedPage = PostsPage(
          items: [buildPost(id: 'curated')],
          totalCount: 1,
        );

        when(
          () => repository.fetchPosts(limit: 2, offset: 0, view: null),
        ).thenAnswer((_) => enriched.future);
        when(
          () => repository.fetchPosts(
            limit: 2,
            offset: 0,
            view: 'curated',
          ),
        ).thenAnswer((_) => curated.future);

        final cubit = buildCubit();
        final firstRequest = cubit.fetchPosts();
        final secondRequest = cubit.setView(PostsView.curated);

        curated.complete(curatedPage);
        await secondRequest;
        enriched.complete(enrichedPage);
        await firstRequest;

        expect(cubit.state.activeView, PostsView.curated);
        expect(cubit.state.posts.map((post) => post.id), ['curated']);
        await cubit.close();
      });
    });

    group('setMinComments', () {
      blocTest<PostsListCubit, PostsListState>(
        'stores the threshold',
        build: buildCubit,
        act: (cubit) => cubit.setMinComments(25),
        expect: () => [const PostsListState(minComments: 25)],
      );

      blocTest<PostsListCubit, PostsListState>(
        'ignores an unchanged threshold',
        build: buildCubit,
        act: (cubit) => cubit.setMinComments(0),
        expect: () => <PostsListState>[],
      );
    });
  });

  group('PostsListState', () {
    test('filters posts below the comment threshold', () {
      final state = PostsListState(
        posts: [
          buildPost(id: '1', commentCount: 2),
          buildPost(id: '2', commentCount: 40),
        ],
        minComments: 10,
      );

      expect(state.filteredPosts.map((p) => p.id), ['2']);
      expect(state.isFiltered, isTrue);
    });

    test('returns posts untouched when no threshold is set', () {
      final posts = [buildPost(id: '1', commentCount: 0)];
      final state = PostsListState(posts: posts);

      expect(state.filteredPosts, same(posts));
      expect(state.isFiltered, isFalse);
    });

    test('shows a full-page loading state only when nothing is loaded', () {
      expect(const PostsListState().isInitialLoading, isTrue);
      expect(
        PostsListState(
          status: PostsListStatus.loading,
          posts: [buildPost()],
        ).isInitialLoading,
        isFalse,
      );
    });

    test('clearError removes a stored failure', () {
      final state = PostsListState(
        error: NetworkException('offline', StackTrace.current),
      );

      expect(state.copyWith(clearError: true).error, isNull);
    });

    test('maps each feed onto the API view term', () {
      expect(PostsView.enriched.term, isNull);
      expect(PostsView.latest.term, 'new');
      expect(PostsView.curated.term, 'curated');
      expect(PostsView.top.term, 'top');
    });
  });
}
