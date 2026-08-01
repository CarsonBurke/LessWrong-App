import 'package:bloc/bloc.dart';
import 'package:lesswrong_app/post/cubit/posts_list_state.dart';
import 'package:lesswrong_app/post/models/models.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';
import 'package:lesswrong_app/post/repository/post_repository_exception.dart';

/// Drives the post feed: tab switching, search, paging and filtering.
class PostsListCubit extends Cubit<PostsListState> {
  PostsListCubit({required PostRepository repository, int pageSize = 20})
    : _repository = repository,
      _pageSize = pageSize,
      super(const PostsListState());

  final PostRepository _repository;
  final int _pageSize;

  /// Identifies the feed/search generation currently shown by the cubit.
  ///
  /// A first-page load supersedes every request for the previous generation.
  /// Pagination captures this value so an old page cannot be appended after a
  /// tab switch, search, refresh, or retry has started.
  int _feedGeneration = 0;

  /// Loads the first page, showing a full-screen loading state.
  Future<void> fetchPosts() => _loadFirstPage(showSpinner: true);

  /// Reloads the first page without clearing what is already on screen.
  ///
  /// Backs the pull-to-refresh gesture.
  Future<void> refresh() => _loadFirstPage(showSpinner: false);

  /// Appends the next page of results.
  Future<void> fetchMore() async {
    if (state.isLoadingMore || !state.hasMore) return;
    if (state.status == PostsListStatus.loading) return;

    final generation = _feedGeneration;
    final requestState = state;
    emit(state.copyWith(isLoadingMore: true, clearError: true));
    try {
      final page = await _fetchPage(
        offset: requestState.posts.length,
        searchQuery: requestState.searchQuery,
        view: requestState.activeView,
      );
      if (isClosed || generation != _feedGeneration) return;
      emit(
        state.copyWith(
          status: PostsListStatus.success,
          posts: [...requestState.posts, ...page.items],
          totalCount: page.totalCount,
          isLoadingMore: false,
        ),
      );
    } on PostRepositoryException catch (error) {
      if (isClosed || generation != _feedGeneration) return;
      emit(state.copyWith(isLoadingMore: false, error: error));
    }
  }

  /// Runs a full-text search, or returns to the active feed when [query] is
  /// empty.
  Future<void> search(String query) async {
    if (query == state.searchQuery) return;
    emit(
      state.copyWith(
        searchQuery: query,
        posts: const [],
        totalCount: 0,
        isLoadingMore: false,
      ),
    );
    await fetchPosts();
  }

  /// Clears the active search and returns to the current feed.
  Future<void> clearSearch() => search('');

  /// Sets the minimum comment count a post must have to be listed.
  void setMinComments(int minComments) {
    if (minComments == state.minComments) return;
    emit(state.copyWith(minComments: minComments));
  }

  /// Switches feeds, dropping any active search.
  Future<void> setView(PostsView view) async {
    if (view == state.activeView) return;
    emit(
      state.copyWith(
        activeView: view,
        posts: const [],
        totalCount: 0,
        searchQuery: '',
        isLoadingMore: false,
      ),
    );
    await fetchPosts();
  }

  Future<void> _loadFirstPage({required bool showSpinner}) async {
    final generation = ++_feedGeneration;
    final requestState = state;
    emit(
      state.copyWith(
        status: showSpinner ? PostsListStatus.loading : null,
        clearError: true,
        isLoadingMore: false,
      ),
    );
    try {
      final page = await _fetchPage(
        offset: 0,
        searchQuery: requestState.searchQuery,
        view: requestState.activeView,
      );
      if (isClosed || generation != _feedGeneration) return;
      emit(
        state.copyWith(
          status: PostsListStatus.success,
          posts: page.items,
          totalCount: page.totalCount,
          isLoadingMore: false,
        ),
      );
    } on PostRepositoryException catch (error) {
      if (isClosed || generation != _feedGeneration) return;
      // Only a load with nothing to fall back on should take over the whole
      // page; a failed refresh keeps the posts that are already visible.
      emit(
        state.copyWith(
          status: state.posts.isEmpty
              ? PostsListStatus.failure
              : PostsListStatus.success,
          error: error,
          isLoadingMore: false,
        ),
      );
    }
  }

  Future<PostsPage> _fetchPage({
    required int offset,
    required String searchQuery,
    required PostsView view,
  }) {
    if (searchQuery.isNotEmpty) {
      return _repository.searchPosts(
        query: searchQuery,
        limit: _pageSize,
        page: offset ~/ _pageSize,
      );
    }
    return _repository.fetchPosts(
      limit: _pageSize,
      offset: offset,
      view: view.term,
    );
  }
}
