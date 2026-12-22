import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/comment/comment_actions.dart';
import 'package:lesswrong_app/comment/widgets/comment_body.dart';
import 'package:lesswrong_app/comment/widgets/comment_meta.dart';
import 'package:lesswrong_app/comment/widgets/comment_tile.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// A comment on its own in a list, away from its discussion. Long ones are
/// cut short until tapped.
class CommentCard extends StatefulWidget {
  const CommentCard(
    this.comment, {
    this.showPost = true,
    this.maxHeight = 260,
    super.key,
  });

  final Comment comment;

  /// Whether to say what the comment is on.
  final bool showPost;
  final double maxHeight;

  @override
  State<CommentCard> createState() => _CommentCardState();
}

class _CommentCardState extends State<CommentCard> {
  /// An edited version, if it was changed from here.
  Comment? _edited;
  int _newReplies = 0;
  bool _isExpanded = false;

  @override
  void didUpdateWidget(CommentCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.comment != widget.comment) _edited = null;
  }

  void _onChanged(Comment comment) {
    // Writing takes a while, and the list may have been reloaded meanwhile.
    if (!mounted) return;
    setState(() {
      if (comment.id == widget.comment.id) {
        _edited = comment;
      } else {
        _newReplies++;
      }
    });
  }

  void _open() => context.push('/comments/${widget.comment.id}');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final comment = _edited ?? widget.comment;
    final author = comment.author;
    final replies = comment.replyCount + _newReplies;
    final body = CommentBody(comment, isSelectable: _isExpanded);
    return InkWell(
      onTap: _open,
      onLongPress: () =>
          showCommentActions(context, comment, onChanged: _onChanged),
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.showPost && comment.postTitle.isNotEmpty)
                    GestureDetector(
                      onTap: () => context.push(comment.location),
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                        child: Text(
                          comment.postTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ),
                  CommentMeta(
                    comment,
                    onAuthorTap: author == null
                        ? null
                        : () => context.push(author.location),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  if (_isExpanded)
                    body
                  else
                    _Preview(
                      maxHeight: widget.maxHeight,
                      onExpand: () => setState(() => _isExpanded = true),
                      child: body,
                    ),
                ],
              ),
            ),
            CommentFooter(comment, onChanged: _onChanged),
            if (replies > 0)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.lg,
                    ),
                  ),
                  onPressed: _open,
                  child: Text(l10n.commentReplies(replies)),
                ),
              ),
            const SizedBox(height: AppSpacing.xs),
          ],
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({
    required this.maxHeight,
    required this.onExpand,
    required this.child,
  });

  final double maxHeight;
  final VoidCallback onExpand;
  final Widget child;

  @override
  Widget build(BuildContext context) => ClippedContent(
    maxHeight: maxHeight,
    clippedAction: Align(
      alignment: Alignment.centerLeft,
      child: TextButton(
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
        ),
        onPressed: onExpand,
        child: Text(context.l10n.readMore),
      ),
    ),
    child: child,
  );
}
