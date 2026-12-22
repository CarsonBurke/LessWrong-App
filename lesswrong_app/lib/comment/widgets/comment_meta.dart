import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/voting.dart';
import 'package:material_ui/material_ui.dart';

/// Who wrote a comment, when, in what capacity, and how it was received.
class CommentMeta extends StatelessWidget {
  const CommentMeta(
    this.comment, {
    this.isPostAuthor = false,
    this.isNew = false,
    this.onAuthorTap,
    super.key,
  });

  final Comment comment;
  final bool isPostAuthor;
  final bool isNew;
  final VoidCallback? onAuthorTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final posted = comment.postedAt;
    return Row(
      children: [
        if (isNew)
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.xs + 2),
            child: Semantics(
              label: l10n.commentNew,
              child: Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ),
          ),
        Flexible(
          child: GestureDetector(
            onTap: onAuthorTap,
            child: Text(
              comment.author?.displayName ?? l10n.authorHidden,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
          ),
        ),
        if (isPostAuthor) _Badge(l10n.commentByPostAuthor),
        if (comment.reviewYear != null) _Badge(l10n.review),
        if (comment.isModerator) _Badge(l10n.commentByModerator),
        Padding(
          padding: const EdgeInsets.only(left: AppSpacing.sm),
          child: KarmaCount(
            context.select<InteractionsCubit, Votes>(
              (cubit) => cubit.state.votesOf(comment.id, comment.votes),
            ),
          ),
        ),
        if (posted != null)
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.sm),
            child: Text(
              l10n.timeAgoShort(posted),
              style: theme.textTheme.labelSmall,
            ),
          ),
        if (comment.isEdited)
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.xs),
            child: Tooltip(
              message: l10n.commentEdited,
              child: Icon(
                Icons.edit_outlined,
                size: 11,
                applyTextScaling: true,
                color: theme.colorScheme.outline,
              ),
            ),
          ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(left: AppSpacing.xs + 2),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: theme.colorScheme.onPrimaryContainer,
        ),
      ),
    );
  }
}
