import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/post/models/models.dart';
import 'package:lesswrong_app/post/repository/post_repository_exception.dart';

enum CommentsStatus { initial, loading, success, failure }

class CommentsState extends Equatable {
  const CommentsState({
    this.status = CommentsStatus.initial,
    this.comments = const [],
    this.totalCount = 0,
    this.error,
    this.isLoadingMore = false,
  });

  final CommentsStatus status;
  final List<Comment> comments;
  final int totalCount;
  final PostRepositoryException? error;
  final bool isLoadingMore;

  bool get hasMore => comments.length < totalCount;

  bool get isInitialLoading =>
      comments.isEmpty &&
      (status == CommentsStatus.initial || status == CommentsStatus.loading);

  /// [comments] arranged into depth-first reply order.
  List<ThreadedComment> get threads => buildCommentThreads(comments);

  CommentsState copyWith({
    CommentsStatus? status,
    List<Comment>? comments,
    int? totalCount,
    PostRepositoryException? error,
    bool clearError = false,
    bool? isLoadingMore,
  }) {
    return CommentsState(
      status: status ?? this.status,
      comments: comments ?? this.comments,
      totalCount: totalCount ?? this.totalCount,
      error: clearError ? null : (error ?? this.error),
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    );
  }

  @override
  List<Object?> get props => [
    status,
    comments,
    totalCount,
    error,
    isLoadingMore,
  ];
}
