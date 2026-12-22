import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/comment/widgets/comment_body.dart';
import 'package:lesswrong_app/comment/widgets/comment_meta.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/feed/widgets/post_tile.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// A post, and the latest few things said about it, if that is why it is
/// shown.
class DiscussionCard extends StatelessWidget {
  const DiscussionCard(this.thread, {super.key});

  final DiscussionThread thread;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PostTile(
        thread.post,
        showExcerpt: thread.comments.isEmpty,
        isSwipeable: thread.comments.isEmpty,
      ),
      for (final comment in thread.comments.take(3)) _Remark(comment),
      if (thread.comments.isNotEmpty) const SizedBox(height: AppSpacing.md),
    ],
  );
}

class _Remark extends StatelessWidget {
  const _Remark(this.comment);

  final Comment comment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final author = comment.author;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Material(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppSpacing.radius),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push(comment.location),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CommentMeta(
                  comment,
                  onAuthorTap: author == null
                      ? null
                      : () => context.push(author.location),
                ),
                if (comment.replyingTo case final name?)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xxs),
                    child: Row(
                      children: [
                        Icon(
                          Icons.reply_rounded,
                          size: 13,
                          applyTextScaling: true,
                          color: colors.outline,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Expanded(
                          child: Text(
                            context.l10n.commentReplyTo(name),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: AppSpacing.xs),
                ClippedContent(
                  maxHeight: 110,
                  child: CommentBody(comment, isSelectable: false),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
