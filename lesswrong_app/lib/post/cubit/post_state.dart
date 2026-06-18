import 'package:lesswrong_app/post/repository/post_repository.dart';

enum PostStatus { initial, loading, success, failure }

class PostState {
  const PostState({
    this.status = PostStatus.initial,
    this.post,
    this.error = '',
  });

  final PostStatus status;
  final LessWrongPost? post;
  final String error;

  PostState copyWith({
    PostStatus? status,
    LessWrongPost? post,
    String? error,
  }) {
    return PostState(
      status: status ?? this.status,
      post: post ?? this.post,
      error: error ?? this.error,
    );
  }
}
