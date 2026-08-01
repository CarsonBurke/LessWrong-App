import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/post/models/comment.dart';
import 'package:lesswrong_app/post/models/post.dart';

/// One page of results plus the size of the full collection, so callers can
/// tell whether another page is worth requesting.
class Paginated<T> extends Equatable {
  const Paginated({required this.items, required this.totalCount});

  /// An empty page — useful as a default and in tests.
  const Paginated.empty() : items = const [], totalCount = 0;

  final List<T> items;

  /// Total number of records available server-side, not just in [items].
  final int totalCount;

  /// Whether the server holds records beyond the ones already fetched.
  bool get hasMore => items.length < totalCount;

  @override
  List<Object?> get props => [items, totalCount];
}

/// A page of [Post]s.
typedef PostsPage = Paginated<Post>;

/// A page of [Comment]s.
typedef CommentsPage = Paginated<Comment>;
