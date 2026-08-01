import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/post/models/models.dart';
import 'package:lesswrong_app/post/repository/post_repository_exception.dart';

enum PostsListStatus { initial, loading, success, failure }

/// The LessWrong feeds the list can show.
enum PostsView {
  /// LessWrong's default, personalised frontpage.
  enriched(null),

  /// Most recently published first.
  latest('new'),

  /// Hand-picked by the LessWrong team.
  curated('curated'),

  /// Highest karma first.
  top('top');

  const PostsView(this.term);

  /// The `view` term the API expects, or `null` for the default feed.
  final String? term;
}

class PostsListState extends Equatable {
  const PostsListState({
    this.status = PostsListStatus.initial,
    this.posts = const [],
    this.totalCount = 0,
    this.error,
    this.isLoadingMore = false,
    this.searchQuery = '',
    this.minComments = 0,
    this.activeView = PostsView.enriched,
  });

  final PostsListStatus status;
  final List<Post> posts;
  final int totalCount;

  /// The most recent failure, or `null` if the last request succeeded.
  ///
  /// This can be set while [status] is still [PostsListStatus.success]: a
  /// refresh or a "load more" that fails leaves the already-loaded posts on
  /// screen and reports the error alongside them.
  final PostRepositoryException? error;
  final bool isLoadingMore;
  final String searchQuery;
  final int minComments;
  final PostsView activeView;

  bool get isSearching => searchQuery.isNotEmpty;

  bool get hasMore => posts.length < totalCount;

  /// Whether the user has narrowed the feed in any way.
  bool get isFiltered => isSearching || minComments > 0;

  /// Whether the whole page should show a loading state, as opposed to an
  /// inline one over content that is already visible.
  bool get isInitialLoading =>
      posts.isEmpty &&
      (status == PostsListStatus.initial || status == PostsListStatus.loading);

  /// Posts remaining after the client-side comment count filter.
  ///
  /// The API cannot filter on comment count, so this applies to whichever
  /// pages have been fetched so far.
  List<Post> get filteredPosts {
    if (minComments <= 0) return posts;
    return posts.where((post) => post.commentCount >= minComments).toList();
  }

  PostsListState copyWith({
    PostsListStatus? status,
    List<Post>? posts,
    int? totalCount,
    PostRepositoryException? error,
    bool clearError = false,
    bool? isLoadingMore,
    String? searchQuery,
    int? minComments,
    PostsView? activeView,
  }) {
    return PostsListState(
      status: status ?? this.status,
      posts: posts ?? this.posts,
      totalCount: totalCount ?? this.totalCount,
      error: clearError ? null : (error ?? this.error),
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      searchQuery: searchQuery ?? this.searchQuery,
      minComments: minComments ?? this.minComments,
      activeView: activeView ?? this.activeView,
    );
  }

  @override
  List<Object?> get props => [
    status,
    posts,
    totalCount,
    error,
    isLoadingMore,
    searchQuery,
    minComments,
    activeView,
  ];
}
