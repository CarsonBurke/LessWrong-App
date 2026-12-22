import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/compose/comment_composer.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/subscriptions/widgets/subscriptions_sheet.dart';
import 'package:lesswrong_app/voting/voting.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the composer to answer [comment], and passes on what was posted.
Future<void> replyToComment(
  BuildContext context,
  Comment comment, {
  required ValueChanged<Comment> onPosted,
  String? quote,
}) async {
  final posted = await showCommentComposer(
    context,
    ComposeReply(comment, quote: quote),
  );
  if (posted != null) onPosted(posted);
}

/// Everything that can be done with a comment.
Future<void> showCommentActions(
  BuildContext context,
  Comment comment, {
  required ValueChanged<Comment> onChanged,
}) {
  final l10n = context.l10n;
  final user = context.account;
  final isMine = user != null && comment.author?.id == user.id;
  final interactions = context.read<InteractionsCubit>();
  final isBookmarked = interactions.state.isBookmarked(
    comment.id,
    original: comment.isBookmarked,
  );
  final author = comment.author;

  return showActionSheet(
    context,
    actions: [
      SheetAction(
        icon: Icons.share_outlined,
        label: l10n.share,
        onSelected: () => unawaited(shareLocation(comment.location)),
      ),
      SheetAction(
        icon: Icons.link_rounded,
        label: l10n.copyLink,
        onSelected: () => unawaited(copyLink(context, comment.location)),
      ),
      SheetAction(
        icon: Icons.copy_rounded,
        label: l10n.copyText,
        onSelected: () {
          final text = getIt<ContentCache>().parse(comment.html).plainText;
          unawaited(Clipboard.setData(ClipboardData(text: text)));
        },
      ),
      if (user != null)
        SheetAction(
          icon: isBookmarked
              ? Icons.bookmark_remove_outlined
              : Icons.bookmark_add_outlined,
          label: isBookmarked ? l10n.bookmarkRemove : l10n.bookmarkAdd,
          onSelected: () => interactions.setBookmarked(
            DocumentKind.comment,
            comment.id,
            isBookmarked: !isBookmarked,
          ),
        ),
      if (user != null)
        SheetAction(
          icon: Icons.notifications_none_rounded,
          label: l10n.inboxNotifications,
          onSelected: () => showSubscriptionsSheet(context, {
            l10n.subscriptionsThisComment: [
              SubscriptionOption(
                SubscriptionKind.commentReplies.to(comment.id),
                l10n.followReplies,
                isOnByDefault:
                    isMine &&
                    user.setting('auto_subscribe_to_my_comments') == true,
              ),
            ],
            if (author != null && !isMine)
              author.displayName: userSubscriptions(l10n, author),
          }),
        ),
      if (author != null)
        SheetAction(
          icon: Icons.person_outline_rounded,
          label: author.displayName,
          onSelected: () => context.push(author.location),
        ),
      if (isMine) ...[
        SheetAction(
          icon: Icons.edit_outlined,
          label: l10n.edit,
          onSelected: () async {
            final edited = await showCommentComposer(
              context,
              ComposeEdit(comment),
            );
            if (edited != null) onChanged(edited);
          },
        ),
        SheetAction(
          icon: Icons.strikethrough_s_rounded,
          label: comment.isRetracted
              ? l10n.commentUnretract
              : l10n.commentRetract,
          onSelected: () => _attempt(
            context,
            () async => onChanged(
              await getIt<CommentsRepository>().setRetracted(
                comment.id,
                isRetracted: !comment.isRetracted,
              ),
            ),
          ),
        ),
        SheetAction(
          icon: Icons.delete_outline_rounded,
          label: l10n.delete,
          isDestructive: true,
          onSelected: () async {
            final isSure = await confirm(
              context,
              title: l10n.commentDeleteTitle,
              action: l10n.delete,
            );
            if (!isSure || !context.mounted) return;
            await _attempt(
              context,
              () async => onChanged(
                await getIt<CommentsRepository>().delete(comment.id),
              ),
            );
          },
        ),
      ] else if (user != null)
        SheetAction(
          icon: Icons.flag_outlined,
          label: l10n.report,
          onSelected: () => reportContent(
            context,
            location: comment.location,
            commentId: comment.id,
          ),
        ),
    ],
  );
}

/// Asks what is wrong and tells the moderators.
Future<void> reportContent(
  BuildContext context, {
  required String location,
  String? commentId,
  String? postId,
}) async {
  final l10n = context.l10n;
  final reason = await showDialog<String>(
    context: context,
    builder: (_) => const _ReportDialog(),
  );
  if (reason == null || !context.mounted) return;
  await _attempt(context, () async {
    await getIt<CommentsRepository>().report(
      link: location,
      description: reason,
      commentId: commentId,
      postId: postId,
    );
    if (context.mounted) context.showMessage(l10n.reportSent);
  });
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog();

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.l10n.report),
    content: TextField(
      controller: _reason,
      autofocus: true,
      minLines: 2,
      maxLines: 5,
      decoration: InputDecoration(hintText: context.l10n.reportHint),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: Text(context.l10n.cancel),
      ),
      ValueListenableBuilder(
        valueListenable: _reason,
        builder: (context, value, _) => FilledButton(
          onPressed: value.text.trim().isEmpty
              ? null
              : () => Navigator.pop(context, value.text.trim()),
          child: Text(context.l10n.send),
        ),
      ),
    ],
  );
}

Future<void> _attempt(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
  } on ApiException catch (error) {
    if (context.mounted) context.showFailure(error);
  }
}
