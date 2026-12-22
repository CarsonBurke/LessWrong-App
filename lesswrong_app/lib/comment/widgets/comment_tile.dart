import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/comment/comment_actions.dart';
import 'package:lesswrong_app/comment/cubit/comment_thread_cubit.dart';
import 'package:lesswrong_app/comment/widgets/comment_body.dart';
import 'package:lesswrong_app/comment/widgets/comment_meta.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/votes_repository.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/voting.dart';
import 'package:lesswrong_app/widgets/comment_count.dart';
import 'package:material_ui/material_ui.dart';

/// One comment in a thread, indented by a guide line per ancestor. Tapping a
/// guide collapses the thread it belongs to, however far up that began.
class CommentTile extends StatelessWidget {
  const CommentTile({
    required this.entry,
    required this.onToggle,
    required this.onChanged,
    this.postAuthorId,
    this.isFocused = false,
    this.canReply = true,
    super.key,
  });

  final ThreadComment entry;

  /// Collapses or expands the comment with the given id.
  final ValueChanged<String> onToggle;

  /// Called with a reply just written, or an edited copy of this comment.
  final ValueChanged<Comment> onChanged;
  final String? postAuthorId;
  final bool isFocused;
  final bool canReply;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final comment = entry.comment;
    // Past the limit, the innermost guides are kept: they are the ones whose
    // threads the reader can still see.
    final guides = entry.ancestors.sublist(
      math.max(0, entry.ancestors.length - AppSpacing.maxCommentDepth),
    );
    return ColoredBox(
      color: isFocused
          ? theme.colorScheme.primaryContainer.withValues(alpha: 0.35)
          : Colors.transparent,
      child: Stack(
        children: [
          Padding(
            padding: EdgeInsets.only(
              left: AppSpacing.sm + guides.length * AppSpacing.commentIndent,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (entry.depth == 0)
                  const Padding(
                    padding: EdgeInsets.only(left: AppSpacing.sm),
                    child: Divider(),
                  ),
                _Header(
                  entry: entry,
                  isPostAuthor:
                      postAuthorId != null &&
                      comment.author?.id == postAuthorId,
                  onTap: () => onToggle(comment.id),
                  onLongPress: () => showCommentActions(
                    context,
                    comment,
                    onChanged: onChanged,
                  ),
                ),
                if (!entry.isCollapsed) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.sm,
                      0,
                      AppSpacing.lg,
                      0,
                    ),
                    child: CommentBody(
                      comment,
                      onQuote: canReply
                          ? (text) => replyToComment(
                              context,
                              comment,
                              quote: text,
                              onPosted: onChanged,
                            )
                          : null,
                    ),
                  ),
                  if (!comment.isDeleted)
                    CommentFooter(
                      comment,
                      canReply: canReply,
                      onChanged: onChanged,
                    ),
                ],
              ],
            ),
          ),
          for (final (index, ancestor) in guides.indexed)
            Positioned(
              top: 0,
              bottom: 0,
              left: AppSpacing.sm + index * AppSpacing.commentIndent,
              child: _Guide(onTap: () => onToggle(ancestor)),
            ),
        ],
      ),
    );
  }
}

class _Guide extends StatelessWidget {
  const _Guide({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onTap: onTap,
    child: SizedBox(
      width: AppSpacing.commentIndent,
      child: Center(
        child: Container(
          width: 1.2,
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      ),
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({
    required this.entry,
    required this.isPostAuthor,
    required this.onTap,
    required this.onLongPress,
  });

  final ThreadComment entry;
  final bool isPostAuthor;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final author = entry.comment.author;
    return Semantics(
      expanded: !entry.isCollapsed,
      onTapHint: entry.isCollapsed ? l10n.commentExpand : l10n.commentCollapse,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.xs + 2,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (entry.comment.promotedBy case final name?)
                Text(
                  l10n.commentPromotedBy(name),
                  style: theme.textTheme.labelSmall,
                ),
              Row(
                children: [
                  Expanded(
                    child: CommentMeta(
                      entry.comment,
                      isPostAuthor: isPostAuthor,
                      isNew: entry.isNew,
                      onAuthorTap: author == null
                          ? null
                          : () => context.push(author.location),
                    ),
                  ),
                  if (entry.isCollapsed) ...[
                    if (entry.hiddenCount > 0)
                      Padding(
                        padding: const EdgeInsets.only(left: AppSpacing.sm),
                        child: CommentCount(
                          entry.hiddenCount,
                          semanticsLabel: l10n.commentRepliesHidden(
                            entry.hiddenCount,
                          ),
                        ),
                      ),
                    Icon(
                      Icons.unfold_more_rounded,
                      size: 16,
                      applyTextScaling: true,
                      color: theme.colorScheme.outline,
                    ),
                  ],
                ],
              ),
              if (entry.isCollapsed && !entry.comment.isDeleted)
                Text(
                  _beginningOf(entry.comment, l10n),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Enough of a comment to fill a line. It was parsed to be shown in full,
  /// or will be.
  static String _beginningOf(Comment comment, AppLocalizations l10n) {
    final document = getIt<ContentCache>().parse(comment.html);
    final text = beginningOf(document, length: 160);
    final isSpoiler = document.blocks.any((block) => block is SpoilerBlock);
    return text.isEmpty && isSpoiler ? l10n.formatSpoiler : text;
  }
}

/// Votes, reactions and the reply button.
class CommentFooter extends StatelessWidget {
  const CommentFooter(
    this.comment, {
    required this.onChanged,
    this.canReply = true,
    super.key,
  });

  final Comment comment;
  final ValueChanged<Comment> onChanged;
  final bool canReply;

  /// What all of the buttons need at full size, with scores in the thousands.
  static const _fullWidth = 376.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth < _fullWidth
        // Deep in a thread, slightly smaller buttons still fit on one line.
        ? IconButtonTheme(
            data: IconButtonThemeData(
              style: IconButton.styleFrom(
                minimumSize: const Size.square(40),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            child: _buttons(context, voteSize: 34, spacing: 0),
          )
        : _buttons(context, voteSize: 38, spacing: AppSpacing.sm),
  );

  Widget _buttons(
    BuildContext context, {
    required double voteSize,
    required double spacing,
  }) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(right: spacing),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // With large text, one line may not be enough.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: spacing,
                children: [
                  VoteControl(
                    kind: DocumentKind.comment,
                    id: comment.id,
                    votes: comment.votes,
                    size: voteSize,
                  ),
                  if (comment.votes.hasAgreementAxis)
                    VoteControl(
                      kind: DocumentKind.comment,
                      id: comment.id,
                      votes: comment.votes,
                      axis: VoteAxis.agreement,
                      size: voteSize,
                    ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (comment.votes.hasReactions)
                    ReactButton(
                      kind: DocumentKind.comment,
                      id: comment.id,
                      votes: comment.votes,
                    ),
                  if (canReply)
                    IconButton(
                      tooltip: context.l10n.reply,
                      icon: const Icon(Icons.reply_rounded, size: 20),
                      color: theme.colorScheme.onSurfaceVariant,
                      onPressed: () => replyToComment(
                        context,
                        comment,
                        onPosted: onChanged,
                      ),
                    ),
                  IconButton(
                    tooltip: context.l10n.more,
                    icon: const Icon(Icons.more_horiz_rounded, size: 20),
                    color: theme.colorScheme.outline,
                    onPressed: () => showCommentActions(
                      context,
                      comment,
                      onChanged: onChanged,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (comment.votes.hasReactions)
            Padding(
              padding: const EdgeInsets.only(left: AppSpacing.xs),
              child: ReactionBar(
                kind: DocumentKind.comment,
                id: comment.id,
                votes: comment.votes,
                canAdd: false,
              ),
            ),
        ],
      ),
    );
  }
}
