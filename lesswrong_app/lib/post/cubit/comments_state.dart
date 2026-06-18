import 'package:lesswrong_app/post/repository/post_repository.dart';

enum CommentsStatus { initial, loading, success, failure }

class CommentsState {
  const CommentsState({
    this.status = CommentsStatus.initial,
    this.comments = const [],
    this.totalCount = 0,
    this.error = '',
  });

  final CommentsStatus status;
  final List<LessWrongComment> comments;
  final int totalCount;
  final String error;

  bool get hasMore => comments.length < totalCount;
  bool get isLoadingMore =>
      status == CommentsStatus.loading && comments.isNotEmpty;

  CommentsState copyWith({
    CommentsStatus? status,
    List<LessWrongComment>? comments,
    int? totalCount,
    String? error,
  }) {
    return CommentsState(
      status: status ?? this.status,
      comments: comments ?? this.comments,
      totalCount: totalCount ?? this.totalCount,
      error: error ?? this.error,
    );
  }
}
