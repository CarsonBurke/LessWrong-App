import 'package:lesswrong_app/post/repository/post_repository.dart';

enum PostsListStatus { initial, loading, success, failure }

enum PostsView { enriched, latest, curated, top }

class PostsListState {
  const PostsListState({
    this.status = PostsListStatus.initial,
    this.posts = const [],
    this.totalCount = 0,
    this.error = '',
    this.searchQuery = '',
    this.minComments = 0,
    this.activeView = PostsView.enriched,
  });

  final PostsListStatus status;
  final List<LessWrongPost> posts;
  final int totalCount;
  final String error;
  final String searchQuery;
  final int minComments;
  final PostsView activeView;

  bool get hasMore => posts.length < totalCount;
  bool get isLoadingMore =>
      status == PostsListStatus.loading && posts.isNotEmpty;

  List<LessWrongPost> get filteredPosts {
    if (minComments <= 0) return posts;
    return posts.where((p) => p.commentCount >= minComments).toList();
  }

  PostsListState copyWith({
    PostsListStatus? status,
    List<LessWrongPost>? posts,
    int? totalCount,
    String? error,
    String? searchQuery,
    int? minComments,
    PostsView? activeView,
  }) {
    return PostsListState(
      status: status ?? this.status,
      posts: posts ?? this.posts,
      totalCount: totalCount ?? this.totalCount,
      error: error ?? this.error,
      searchQuery: searchQuery ?? this.searchQuery,
      minComments: minComments ?? this.minComments,
      activeView: activeView ?? this.activeView,
    );
  }
}
