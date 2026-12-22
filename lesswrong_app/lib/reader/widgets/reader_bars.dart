import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/comment/cubit/comment_thread_cubit.dart';
import 'package:lesswrong_app/feed/post_actions.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/library/cubit/saved_posts_cubit.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/voting.dart';
import 'package:material_ui/material_ui.dart';

const _slideDuration = Duration(milliseconds: 220);

/// Slides a bar off its edge of the screen while the reader scrolls on.
class _HidingBar extends StatelessWidget {
  const _HidingBar({
    required this.isVisible,
    required this.edge,
    required this.child,
  });

  final ValueNotifier<bool> isVisible;

  /// 1 to leave through the bottom, -1 through the top.
  final double edge;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Hidden controls cannot be found by a screen reader.
    final isPinned = MediaQuery.accessibleNavigationOf(context);
    return ValueListenableBuilder(
      valueListenable: isVisible,
      builder: (context, visible, child) => AnimatedSlide(
        duration: _slideDuration,
        curve: Curves.easeOutCubic,
        offset: visible || isPinned ? Offset.zero : Offset(0, edge),
        child: child,
      ),
      child: child,
    );
  }
}

/// Back, and what concerns the page as a whole.
class ReaderTopBar extends StatelessWidget {
  const ReaderTopBar({
    required this.title,
    required this.isVisible,
    required this.isTitleVisible,
    required this.onContents,
    required this.onAppearance,
    required this.onMore,
    this.find,
    super.key,
  });

  final String title;
  final ValueNotifier<bool> isVisible;

  /// Whether the title at the top of the post has scrolled away.
  final ValueNotifier<bool> isTitleVisible;
  final VoidCallback? onContents;
  final VoidCallback onAppearance;
  final VoidCallback? onMore;

  /// Takes over the bar while searching.
  final Widget? find;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final bar = SizedBox(
      height: kToolbarHeight,
      child:
          find ??
          Row(
            children: [
              const SizedBox(width: AppSpacing.xs),
              const BackButton(),
              Expanded(
                child: ValueListenableBuilder(
                  valueListenable: isTitleVisible,
                  builder: (context, visible, child) => AnimatedOpacity(
                    opacity: visible ? 1 : 0,
                    duration: _slideDuration,
                    child: child,
                  ),
                  child: ExcludeSemantics(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ),
              ),
              if (onContents != null)
                IconButton(
                  tooltip: l10n.readerContents,
                  icon: const Icon(Icons.toc_rounded),
                  onPressed: onContents,
                ),
              IconButton(
                tooltip: l10n.appearance,
                icon: const Icon(Icons.text_fields_rounded),
                onPressed: onAppearance,
              ),
              IconButton(
                tooltip: l10n.more,
                icon: const Icon(Icons.more_vert_rounded),
                onPressed: onMore,
              ),
            ],
          ),
    );
    return Align(
      alignment: Alignment.topCenter,
      child: Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top),
            child: ClipRect(
              child: _HidingBar(
                isVisible: isVisible,
                edge: -1,
                child: Material(
                  color: theme.colorScheme.surface,
                  shape: Border(
                    bottom: BorderSide(
                      color: theme.colorScheme.outlineVariant,
                      width: 0.7,
                    ),
                  ),
                  child: bar,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// What one does with a post while reading it, within reach of a thumb. Among
/// the comments it turns into controls for getting around them.
class ReaderBottomBar extends StatelessWidget {
  const ReaderBottomBar({
    required this.post,
    required this.isVisible,
    required this.isInComments,
    required this.progress,
    required this.onComments,
    required this.onWrite,
    required this.onNext,
    required this.onPrevious,
    required this.onNextNew,
    super.key,
  });

  static const height = 52.0;

  final Post post;
  final ValueNotifier<bool> isVisible;
  final ValueNotifier<bool> isInComments;
  final ValueNotifier<double> progress;
  final VoidCallback onComments;
  final VoidCallback onWrite;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final VoidCallback onNextNew;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        _HidingBar(
          isVisible: isVisible,
          edge: 1,
          child: Material(
            color: colors.surfaceContainerLow,
            shape: Border(
              top: BorderSide(color: colors.outlineVariant, width: 0.7),
            ),
            child: SafeArea(
              top: false,
              child: SizedBox(
                height: height,
                child: ValueListenableBuilder(
                  valueListenable: isInComments,
                  builder: (context, inComments, _) => AnimatedSwitcher(
                    duration: const Duration(milliseconds: 160),
                    child: inComments ? _comments(context) : _reading(context),
                  ),
                ),
              ),
            ),
          ),
        ),
        // Stays when the bar leaves.
        ExcludeSemantics(
          child: ValueListenableBuilder(
            valueListenable: progress,
            builder: (context, value, _) => LinearProgressIndicator(
              value: value,
              minHeight: 2.5,
            ),
          ),
        ),
      ],
    );
  }

  Widget _reading(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final isBookmarked = context.select<InteractionsCubit, bool>(
      (cubit) => cubit.state.isBookmarked(post.id, original: post.isBookmarked),
    );
    final isSaved = context.select<SavedPostsCubit, bool>(
      (cubit) => cubit.state.isSaved(post.id),
    );
    return Row(
      key: const ValueKey('reading'),
      children: [
        const SizedBox(width: AppSpacing.sm),
        VoteControl(
          kind: DocumentKind.post,
          id: post.id,
          votes: post.votes,
          size: 44,
        ),
        const Spacer(),
        if (!post.isDraft)
          IconButton(
            tooltip: isSaved ? l10n.savedRemove : l10n.saveOffline,
            icon: Icon(
              isSaved
                  ? Icons.download_done_rounded
                  : Icons.download_for_offline_outlined,
            ),
            color: isSaved ? colors.primary : colors.onSurfaceVariant,
            onPressed: () => toggleSaved(context, post),
          ),
        IconButton(
          tooltip: isBookmarked ? l10n.bookmarkRemove : l10n.bookmarkAdd,
          icon: Icon(
            isBookmarked
                ? Icons.bookmark_rounded
                : Icons.bookmark_border_rounded,
          ),
          color: isBookmarked ? colors.primary : colors.onSurfaceVariant,
          onPressed: () => bookmarkAction(context, post).onSelected(),
        ),
        _CommentsButton(post: post, onPressed: onComments),
        const SizedBox(width: AppSpacing.xs),
      ],
    );
  }

  Widget _comments(BuildContext context) {
    final l10n = context.l10n;
    final newCount = context.select<CommentThreadCubit, int>(
      (cubit) => cubit.state.newCount,
    );
    return Row(
      key: const ValueKey('comments'),
      children: [
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (post.commentsLocked)
                const SizedBox.shrink()
              else
                Flexible(
                  child: TextButton.icon(
                    icon: const Icon(Icons.edit_outlined, size: 20),
                    label: Text(
                      l10n.commentsAdd,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: onWrite,
                  ),
                ),
              if (newCount > 0)
                Flexible(
                  child: TextButton.icon(
                    icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                    label: Text(
                      l10n.commentsNewCount(newCount),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onPressed: onNextNew,
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: l10n.commentsPreviousThread,
          icon: const Icon(Icons.keyboard_arrow_up_rounded),
          onPressed: onPrevious,
        ),
        IconButton(
          tooltip: l10n.commentsNextThread,
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          onPressed: onNext,
        ),
        const SizedBox(width: AppSpacing.xs),
      ],
    );
  }
}

class _CommentsButton extends StatelessWidget {
  const _CommentsButton({required this.post, required this.onPressed});

  final Post post;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final (loaded, newCount) = context.select<CommentThreadCubit, (int, int)>(
      (cubit) => (cubit.state.count, cubit.state.newCount),
    );
    final count = loaded > 0 ? loaded : post.commentCount;
    return Tooltip(
      message: context.l10n.postCommentCount(count),
      child: TextButton.icon(
        icon: Badge(
          isLabelVisible: newCount > 0,
          smallSize: 8,
          child: const Icon(Icons.mode_comment_outlined, size: 20),
        ),
        label: Text('$count'),
        onPressed: onPressed,
      ),
    );
  }
}
