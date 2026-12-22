import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/resource/resource.dart';

/// A row of the thread as displayed.
sealed class ThreadEntry extends Equatable {
  const ThreadEntry();
}

/// Introduces the answers to a question, or the comments below them.
final class ThreadSection extends ThreadEntry {
  const ThreadSection({required this.isAnswers, required this.count});

  final bool isAnswers;
  final int count;

  @override
  List<Object?> get props => [isAnswers, count];
}

final class ThreadComment extends ThreadEntry {
  const ThreadComment({
    required this.comment,
    required this.depth,
    required this.isCollapsed,
    required this.hiddenCount,
    required this.isNew,
    required this.ancestors,
  });

  final Comment comment;
  final int depth;
  final bool isCollapsed;

  /// Replies hidden because this comment is collapsed.
  final int hiddenCount;
  final bool isNew;

  /// Ids from the root down, for collapsing from the depth guides.
  final List<String> ancestors;

  @override
  List<Object?> get props => [
    comment,
    depth,
    isCollapsed,
    hiddenCount,
    isNew,
    ancestors,
  ];
}

class CommentThreadState extends Equatable {
  const CommentThreadState({
    this.entries = const [],
    this.count = 0,
    this.sort = CommentSort.top,
    this.isLoading = true,
    this.cachedAt,
    this.error,
    this.focusedId,
  });

  final List<ThreadEntry> entries;

  /// All comments, including collapsed ones.
  final int count;
  final CommentSort sort;
  final bool isLoading;
  final DateTime? cachedAt;
  final ApiException? error;

  /// The comment a link pointed at.
  final String? focusedId;

  bool get hasLoaded => count > 0 || (!isLoading && error == null);

  int get newCount =>
      entries.where((entry) => entry is ThreadComment && entry.isNew).length;

  /// Position of a comment among [entries], or -1.
  int indexOf(String commentId) => entries.indexWhere(
    (entry) => entry is ThreadComment && entry.comment.id == commentId,
  );

  @override
  List<Object?> get props => [
    entries,
    count,
    sort,
    isLoading,
    cachedAt,
    error,
    focusedId,
  ];
}

/// Loads a discussion and decides what of it is visible.
class CommentThreadCubit extends Cubit<CommentThreadState> {
  CommentThreadCubit(
    Stream<Snapshot<List<Comment>>> Function() watch, {
    CommentSort sort = CommentSort.top,
    String? focusedId,
    this._userId,
  }) : _resource = ResourceCubit(watch),
       super(CommentThreadState(sort: sort, focusedId: focusedId)) {
    _subscription = _resource.stream.listen(_onLoaded);
  }

  /// Comments the community voted below this start out collapsed.
  static const _collapseBelow = -4;

  final ResourceCubit<List<Comment>> _resource;
  final String? _userId;
  late final StreamSubscription<ResourceState<List<Comment>>> _subscription;

  List<Comment> _comments = const [];

  /// What the reader has explicitly opened or closed.
  final Map<String, bool> _collapsed = {};
  DateTime? _newSince;

  List<Comment> get comments => _comments;

  Future<void> load() => _resource.load();

  /// Marks comments posted after [time] as new.
  void markNewSince(DateTime? time) {
    _newSince = time;
    _emit();
  }

  void sortBy(CommentSort sort) => _emit(sort: sort);

  void toggle(String commentId) {
    final entry = state.entries
        .whereType<ThreadComment>()
        .where((entry) => entry.comment.id == commentId)
        .firstOrNull;
    if (entry == null) return;
    _collapsed[commentId] = !entry.isCollapsed;
    _emit();
  }

  void setAllCollapsed({required bool isCollapsed}) {
    for (final comment in _comments) {
      if (comment.parentId == null) _collapsed[comment.id] = isCollapsed;
    }
    _emit();
  }

  /// Opens everything above a comment, so that it can be scrolled to.
  void reveal(String commentId) {
    final byId = {for (final comment in _comments) comment.id: comment};
    var parent = byId[commentId]?.parentId;
    _collapsed[commentId] = false;
    while (parent != null) {
      _collapsed[parent] = false;
      parent = byId[parent]?.parentId;
    }
    _emit(focusedId: commentId);
  }

  /// Shows a comment that has just been written or changed.
  void put(Comment comment) {
    _comments = [
      for (final existing in _comments)
        if (existing.id == comment.id) comment else existing,
      if (_comments.every((existing) => existing.id != comment.id)) comment,
    ];
    if (comment.parentId case final parent?) _collapsed[parent] = false;
    _emit();
  }

  void _onLoaded(ResourceState<List<Comment>> resource) {
    _comments = resource.data ?? const [];
    _emit();
  }

  void _emit({CommentSort? sort, String? focusedId}) {
    if (isClosed) return;
    final order = sort ?? state.sort;
    final focus = focusedId ?? state.focusedId;
    final resource = _resource.state;
    emit(
      CommentThreadState(
        entries: _flatten(order, focus),
        count: _comments.length,
        sort: order,
        isLoading: resource.isLoading,
        cachedAt: resource.cachedAt,
        error: resource.error,
        focusedId: focus,
      ),
    );
  }

  List<ThreadEntry> _flatten(CommentSort sort, String? focusedId) {
    final roots = buildCommentTree(_comments, sort: sort);
    final answers = roots.where((root) => root.comment.isAnswer).toList();
    final others = roots.where((root) => !root.comment.isAnswer).toList();
    final entries = <ThreadEntry>[];

    void add(CommentNode node, List<String> ancestors) {
      final comment = node.comment;
      final isCollapsed =
          _collapsed[comment.id] ??
          (comment.votes.score < _collapseBelow &&
              !node.flattened.any((reply) => reply.id == focusedId));
      entries.add(
        ThreadComment(
          comment: comment,
          depth: ancestors.length,
          isCollapsed: isCollapsed,
          hiddenCount: isCollapsed ? node.descendantCount : 0,
          isNew: _isNew(comment),
          ancestors: ancestors,
        ),
      );
      if (isCollapsed) return;
      for (final reply in node.replies) {
        add(reply, [...ancestors, comment.id]);
      }
    }

    if (answers.isNotEmpty) {
      entries.add(ThreadSection(isAnswers: true, count: answers.length));
      for (final root in answers) {
        add(root, const []);
      }
      if (others.isNotEmpty) {
        entries.add(ThreadSection(isAnswers: false, count: others.length));
      }
    }
    for (final root in others) {
      add(root, const []);
    }
    return entries;
  }

  bool _isNew(Comment comment) {
    final since = _newSince;
    final posted = comment.postedAt;
    return since != null &&
        posted != null &&
        posted.isAfter(since) &&
        comment.author?.id != _userId;
  }

  @override
  Future<void> close() async {
    await _subscription.cancel();
    await _resource.close();
    return super.close();
  }
}
