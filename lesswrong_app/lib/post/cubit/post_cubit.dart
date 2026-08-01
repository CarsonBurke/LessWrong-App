import 'package:bloc/bloc.dart';
import 'package:lesswrong_app/post/cubit/post_state.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';
import 'package:lesswrong_app/post/repository/post_repository_exception.dart';

/// Loads a single post, including its rendered body.
class PostCubit extends Cubit<PostState> {
  PostCubit({required PostRepository repository})
    : _repository = repository,
      super(const PostState());

  final PostRepository _repository;

  /// Fetches the post identified by [postId].
  Future<void> fetchPost(String postId) async {
    emit(state.copyWith(status: PostStatus.loading, clearError: true));
    try {
      final post = await _repository.fetchPost(postId);
      if (isClosed) return;
      emit(state.copyWith(status: PostStatus.success, post: post));
    } on PostRepositoryException catch (error) {
      if (isClosed) return;
      emit(state.copyWith(status: PostStatus.failure, error: error));
    }
  }
}
