import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/post/models/models.dart';
import 'package:lesswrong_app/post/repository/post_repository_exception.dart';

enum PostStatus { initial, loading, success, failure }

class PostState extends Equatable {
  const PostState({this.status = PostStatus.initial, this.post, this.error});

  final PostStatus status;
  final Post? post;
  final PostRepositoryException? error;

  PostState copyWith({
    PostStatus? status,
    Post? post,
    PostRepositoryException? error,
    bool clearError = false,
  }) {
    return PostState(
      status: status ?? this.status,
      post: post ?? this.post,
      error: clearError ? null : (error ?? this.error),
    );
  }

  @override
  List<Object?> get props => [status, post, error];
}
