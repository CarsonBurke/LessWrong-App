import 'package:flutter/material.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/post/models/models.dart';
import 'package:lesswrong_app/post/widgets/comment_tile.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';

/// The comment thread for a post, as a lazily built sliver.
///
/// Threads stay flat so the list can still be built on demand; collapsing a
/// comment simply filters its descendants out of the visible list.
class CommentsSliver extends StatefulWidget {
  const CommentsSliver({
    required this.threads,
    required this.totalCount,
    required this.isLoading,
    required this.isLoadingMore,
    required this.hasMore,
    required this.onLoadMore,
    super.key,
  });

  final List<ThreadedComment> threads;
  final int totalCount;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final VoidCallback onLoadMore;

  @override
  State<CommentsSliver> createState() => _CommentsSliverState();
}

class _CommentsSliverState extends State<CommentsSliver> {
  final _collapsed = <String>{};

  void _toggle(String commentId) {
    setState(() {
      if (!_collapsed.remove(commentId)) _collapsed.add(commentId);
    });
  }

  /// Drops any comment sitting underneath a collapsed ancestor.
  List<ThreadedComment> get _visibleThreads {
    if (_collapsed.isEmpty) return widget.threads;

    final visible = <ThreadedComment>[];
    int? hiddenBelowDepth;

    for (final thread in widget.threads) {
      if (hiddenBelowDepth != null && thread.depth > hiddenBelowDepth) {
        continue;
      }
      hiddenBelowDepth = null;
      visible.add(thread);
      if (_collapsed.contains(thread.comment.id)) {
        hiddenBelowDepth = thread.depth;
      }
    }
    return visible;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final threads = _visibleThreads;

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: ReadableWidth(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Divider(),
                  const SizedBox(height: AppSpacing.lg),
                  Text(
                    l10n.commentsTitle,
                    style: theme.textTheme.headlineSmall,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (widget.isLoading && threads.isEmpty)
          const SliverToBoxAdapter(child: LoadingFooter())
        else if (threads.isEmpty)
          SliverToBoxAdapter(
            child: ReadableWidth(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  l10n.commentsEmpty,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ),
          )
        else
          SliverList.builder(
            itemCount: threads.length,
            itemBuilder: (context, index) {
              final thread = threads[index];
              return RepaintBoundary(
                child: ReadableWidth(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                    child: CommentTile(
                      key: ValueKey(thread.comment.id),
                      thread: thread,
                      isCollapsed: _collapsed.contains(thread.comment.id),
                      onToggleCollapse: () => _toggle(thread.comment.id),
                    ),
                  ),
                ),
              );
            },
          ),
        if (widget.isLoadingMore)
          const SliverToBoxAdapter(child: LoadingFooter())
        else if (widget.hasMore)
          SliverToBoxAdapter(
            child: ReadableWidth(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm,
                ),
                child: OutlinedButton(
                  onPressed: widget.onLoadMore,
                  child: Text(
                    l10n.commentsLoadMore(
                      widget.threads.length,
                      widget.totalCount,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
