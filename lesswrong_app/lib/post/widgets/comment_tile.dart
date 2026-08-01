import 'package:flutter/material.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/post/models/models.dart';
import 'package:lesswrong_app/post/widgets/html_content.dart';
import 'package:lesswrong_app/theme/theme.dart';

/// A single comment within a thread.
///
/// Indentation comes from [ThreadedComment.depth] and is capped at
/// [AppSpacing.maxCommentDepth] so deep threads stay readable on a phone.
class CommentTile extends StatelessWidget {
  const CommentTile({
    required this.thread,
    required this.isCollapsed,
    required this.onToggleCollapse,
    super.key,
  });

  final ThreadedComment thread;

  /// Whether this comment's replies are currently hidden.
  final bool isCollapsed;
  final VoidCallback onToggleCollapse;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final comment = thread.comment;
    final isRoot = thread.depth == 0;
    final indent =
        thread.depth.clamp(0, AppSpacing.maxCommentDepth) *
        AppSpacing.commentIndent;

    return Padding(
      padding: EdgeInsets.only(left: indent, bottom: AppSpacing.md),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          border: Border(
            left: BorderSide(
              color: isRoot
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant,
              width: 2,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _CommentHeader(
              thread: thread,
              isCollapsed: isCollapsed,
              onToggleCollapse: onToggleCollapse,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.md,
              ),
              child: isCollapsed
                  ? Text(
                      l10n.commentRepliesHidden(thread.descendantCount),
                      style: theme.textTheme.labelSmall,
                    )
                  : HtmlContent(
                      data: comment.htmlContent,
                      baseStyle: theme.textTheme.bodyMedium,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CommentHeader extends StatelessWidget {
  const _CommentHeader({
    required this.thread,
    required this.isCollapsed,
    required this.onToggleCollapse,
  });

  final ThreadedComment thread;
  final bool isCollapsed;
  final VoidCallback onToggleCollapse;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final comment = thread.comment;

    final header = Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Flexible(
            child: Text(
              comment.authorName,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Text(
            l10n.postKarma(comment.baseScore),
            style: theme.textTheme.bodySmall,
          ),
          if (comment.postedAt != null) ...[
            const SizedBox(width: AppSpacing.md),
            Flexible(
              child: Text(
                l10n.timeAgo(comment.postedAt!),
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall,
              ),
            ),
          ],
          if (thread.hasReplies) ...[
            const Spacer(),
            Icon(
              isCollapsed ? Icons.expand_more : Icons.expand_less,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ],
        ],
      ),
    );

    if (!thread.hasReplies) return header;

    return Semantics(
      button: true,
      label: isCollapsed ? l10n.commentExpand : l10n.commentCollapse,
      child: InkWell(onTap: onToggleCollapse, child: header),
    );
  }
}
