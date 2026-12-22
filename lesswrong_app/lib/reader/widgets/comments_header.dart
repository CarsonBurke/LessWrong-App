import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/comment/cubit/comment_thread_cubit.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

String commentSortLabel(AppLocalizations l10n, CommentSort sort) =>
    switch (sort) {
      CommentSort.magic => l10n.sortMagic,
      CommentSort.top => l10n.sortTop,
      CommentSort.newest => l10n.sortNewest,
      CommentSort.oldest => l10n.sortOldest,
      CommentSort.recentReplies => l10n.sortRecentReplies,
    };

/// Introduces a discussion: how much of it there is, in what order, and a way
/// to join in.
class CommentsHeader extends StatelessWidget {
  const CommentsHeader({required this.onWrite, this.post, super.key});

  final Post? post;
  final void Function({required bool isAnswer}) onWrite;

  @override
  Widget build(
    BuildContext context,
  ) => BlocBuilder<CommentThreadCubit, CommentThreadState>(
    builder: (context, thread) {
      final theme = Theme.of(context);
      final l10n = context.l10n;
      final cubit = context.read<CommentThreadCubit>();
      final error = thread.error;
      final post = this.post;
      final isLocked = post?.commentsLocked ?? false;
      final isQuestion = post?.isQuestion ?? false;
      final count = thread.count > 0 ? thread.count : post?.commentCount ?? 0;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.xs,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      l10n.commentsCount(count),
                      style: theme.textTheme.titleLarge,
                    ),
                  ),
                ),
                if (thread.count > 1) ...[
                  SortMenu(
                    options: CommentSort.values,
                    selected: thread.sort,
                    label: (sort) => commentSortLabel(l10n, sort),
                    onSelected: cubit.sortBy,
                  ),
                  PopupMenuButton<bool>(
                    tooltip: l10n.more,
                    icon: const Icon(Icons.unfold_more_rounded, size: 20),
                    onSelected: (collapse) =>
                        cubit.setAllCollapsed(isCollapsed: collapse),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: true,
                        child: Text(l10n.commentsCollapseAll),
                      ),
                      PopupMenuItem(
                        value: false,
                        child: Text(l10n.commentsExpandAll),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (isLocked)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: Text(
                l10n.commentsLocked,
                style: theme.textTheme.bodySmall,
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _WriteField(
                      hint: isQuestion ? l10n.composeAnswer : l10n.commentsAdd,
                      onTap: () => onWrite(isAnswer: isQuestion),
                    ),
                  ),
                  if (isQuestion)
                    TextButton(
                      onPressed: () => onWrite(isAnswer: false),
                      child: Text(l10n.commentsAdd),
                    ),
                ],
              ),
            ),
          if (error != null)
            StaleNotice(
              error: error,
              cachedAt: thread.cachedAt,
              onRetry: cubit.load,
            )
          else if (thread.count == 0 && thread.isLoading)
            const SkeletonList(itemCount: 3),
        ],
      );
    },
  );
}

/// Looks like a text field; opens the composer.
class _WriteField extends StatelessWidget {
  const _WriteField({required this.hint, required this.onTap});

  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainer,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 44,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          child: Text(
            hint,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}
