import 'package:bloc/bloc.dart';
import 'package:lesswrong_app/post/cubit/comments_state.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';

class CommentsCubit extends Cubit<CommentsState> {
  CommentsCubit({required PostRepository repository})
      : _repository = repository,
        super(const CommentsState());

  final PostRepository _repository;
  static const _pageSize = 10;

  Future<void> fetchComments(String postId) async {
    emit(state.copyWith(status: CommentsStatus.loading));
    try {
      final page = await _repository.fetchComments(
        postId: postId,
        limit: _pageSize,
      );
      emit(
        state.copyWith(
          status: CommentsStatus.success,
          comments: page.comments,
          totalCount: page.totalCount,
        ),
      );
    } on Exception catch (e) {
      emit(state.copyWith(status: CommentsStatus.failure, error: '$e'));
    }
  }

  Future<void> fetchMore(String postId) async {
    if (!state.hasMore || state.status == CommentsStatus.loading) return;
    emit(state.copyWith(status: CommentsStatus.loading));
    try {
      final page = await _repository.fetchComments(
        postId: postId,
        limit: _pageSize,
        offset: state.comments.length,
      );
      emit(
        state.copyWith(
          status: CommentsStatus.success,
          comments: [...state.comments, ...page.comments],
          totalCount: page.totalCount,
        ),
      );
    } on Exception catch (e) {
      emit(state.copyWith(status: CommentsStatus.failure, error: '$e'));
    }
  }
}
