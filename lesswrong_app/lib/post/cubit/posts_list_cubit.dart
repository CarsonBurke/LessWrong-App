import 'package:bloc/bloc.dart';
import 'package:lesswrong_app/post/cubit/posts_list_state.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';

class PostsListCubit extends Cubit<PostsListState> {
  PostsListCubit({required PostRepository repository})
      : _repository = repository,
        super(const PostsListState());

  final PostRepository _repository;
  static const _pageSize = 10;

  Future<void> fetchPosts() async {
    emit(state.copyWith(status: PostsListStatus.loading));
    try {
      final query = state.searchQuery.isEmpty ? null : state.searchQuery;
      final page = await _repository.fetchPosts(
        limit: _pageSize,
        searchQuery: query,
      );
      emit(
        state.copyWith(
          status: PostsListStatus.success,
          posts: page.posts,
          totalCount: page.totalCount,
        ),
      );
    } on Exception catch (e) {
      emit(state.copyWith(status: PostsListStatus.failure, error: '$e'));
    }
  }

  Future<void> fetchMore() async {
    if (!state.hasMore || state.status == PostsListStatus.loading) return;
    emit(state.copyWith(status: PostsListStatus.loading));
    try {
      final query = state.searchQuery.isEmpty ? null : state.searchQuery;
      final page = await _repository.fetchPosts(
        limit: _pageSize,
        offset: state.posts.length,
        searchQuery: query,
      );
      emit(
        state.copyWith(
          status: PostsListStatus.success,
          posts: [...state.posts, ...page.posts],
          totalCount: page.totalCount,
        ),
      );
    } on Exception catch (e) {
      emit(state.copyWith(status: PostsListStatus.failure, error: '$e'));
    }
  }

  Future<void> search(String query) async {
    emit(
      state.copyWith(
        searchQuery: query,
        posts: [],
        totalCount: 0,
      ),
    );
    await fetchPosts();
  }

  void setMinComments(int minComments) {
    emit(state.copyWith(minComments: minComments));
  }
}
