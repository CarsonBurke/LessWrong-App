import 'package:lesswrong_app/post/repository/post_repository.dart';

enum PostsListStatus { initial, loading, success, failure }

class PostsListState {
  const PostsListState({
    this.status = PostsListStatus.initial,
    this.posts = const [],
    this.totalCount = 0,
    this.error = '',
  });

  final PostsListStatus status;
  final List<LessWrongPost> posts;
  final int totalCount;
  final String error;

  bool get hasMore => posts.length < totalCount;
  bool get isLoadingMore =>
      status == PostsListStatus.loading && posts.isNotEmpty;

  PostsListState copyWith({
    PostsListStatus? status,
    List<LessWrongPost>? posts,
    int? totalCount,
    String? error,
  }) {
    return PostsListState(
      status: status ?? this.status,
      posts: posts ?? this.posts,
      totalCount: totalCount ?? this.totalCount,
      error: error ?? this.error,
    );
  }
}
