import 'package:bloc/bloc.dart';
import 'package:lesswrong_app/post/cubit/comments_state.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';
import 'package:lesswrong_app/post/repository/post_repository_exception.dart';

/// Loads a post's comments, one page at a time.
class CommentsCubit extends Cubit<CommentsState> {
  CommentsCubit({
    required PostRepository repository,
    required String postId,
    int pageSize = 25,
  }) : _repository = repository,
       _postId = postId,
       _pageSize = pageSize,
       super(const CommentsState());

  final PostRepository _repository;
  final String _postId;
  final int _pageSize;

  /// Loads the first page of comments.
  Future<void> fetchComments() async {
    emit(state.copyWith(status: CommentsStatus.loading, clearError: true));
    try {
      final page = await _repository.fetchComments(
        postId: _postId,
        limit: _pageSize,
      );
      if (isClosed) return;
      emit(
        state.copyWith(
          status: CommentsStatus.success,
          comments: page.items,
          totalCount: page.totalCount,
        ),
      );
    } on PostRepositoryException catch (error) {
      if (isClosed) return;
      emit(state.copyWith(status: CommentsStatus.failure, error: error));
    }
  }

  /// Appends the next page of comments.
  Future<void> fetchMore() async {
    if (state.isLoadingMore || !state.hasMore) return;
    if (state.status == CommentsStatus.loading) return;

    emit(state.copyWith(isLoadingMore: true, clearError: true));
    try {
      final page = await _repository.fetchComments(
        postId: _postId,
        limit: _pageSize,
        offset: state.comments.length,
      );
      if (isClosed) return;
      emit(
        state.copyWith(
          status: CommentsStatus.success,
          comments: [...state.comments, ...page.items],
          totalCount: page.totalCount,
          isLoadingMore: false,
        ),
      );
    } on PostRepositoryException catch (error) {
      if (isClosed) return;
      emit(state.copyWith(isLoadingMore: false, error: error));
    }
  }
}
