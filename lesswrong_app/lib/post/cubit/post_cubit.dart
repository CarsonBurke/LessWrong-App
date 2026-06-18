import 'package:bloc/bloc.dart';
import 'package:lesswrong_app/post/cubit/post_state.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';

class PostCubit extends Cubit<PostState> {
  PostCubit({required PostRepository repository})
      : _repository = repository,
        super(const PostState());

  final PostRepository _repository;

  Future<void> fetchPost(String postId) async {
    emit(state.copyWith(status: PostStatus.loading));
    try {
      final post = await _repository.fetchPost(postId);
      emit(state.copyWith(status: PostStatus.success, post: post));
    } on Exception catch (e) {
      emit(state.copyWith(status: PostStatus.failure, error: e.toString()));
    }
  }
}
