import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/comment/comment_actions.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/library/cubit/saved_posts_cubit.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/subscriptions/widgets/subscriptions_sheet.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/voting.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Previews a post and offers what can be done with it.
Future<void> showPostActions(BuildContext context, Post post) =>
    showActionSheet(
      context,
      header: _PostPeek(post),
      actions: postActions(context, post),
    );

/// The actions common to a post in a list and a post being read.
List<SheetAction> postActions(BuildContext context, Post post) {
  final l10n = context.l10n;
  final account = context.account;
  final isSignedIn = account != null;
  final interactions = context.read<InteractionsCubit>();
  final isRead = interactions.state.isRead(post.id, original: post.isRead);
  final author = post.author;
  return [
    // Saved posts stay when somebody signs out.
    if (!post.isDraft) savedAction(context, post),
    if (isSignedIn) bookmarkAction(context, post),
    SheetAction(
      icon: Icons.share_outlined,
      label: l10n.share,
      onSelected: () =>
          unawaited(shareLocation(post.location, title: post.title)),
    ),
    SheetAction(
      icon: isRead ? Icons.mark_email_unread_outlined : Icons.done_all_rounded,
      label: isRead ? l10n.markUnread : l10n.markRead,
      onSelected: () => interactions.setRead(
        post.id,
        isRead: !isRead,
        sync: isSignedIn,
      ),
    ),
    if (isSignedIn)
      SheetAction(
        icon: Icons.notifications_none_rounded,
        label: l10n.inboxNotifications,
        onSelected: () => showSubscriptionsSheet(context, {
          l10n.subscriptionsThisPost: [
            SubscriptionOption(
              SubscriptionKind.postComments.to(post.id),
              l10n.followComments,
              isOnByDefault:
                  author?.id == account.id &&
                  account.setting('auto_subscribe_to_my_posts') == true,
            ),
          ],
          if (author != null && author.id != account.id)
            author.displayName: userSubscriptions(l10n, author),
        }),
      ),
    if (author != null && author.slug.isNotEmpty)
      SheetAction(
        icon: Icons.person_outline_rounded,
        label: author.displayName,
        onSelected: () => context.push(author.location),
      ),
    if (isSignedIn && author?.id != account.id) ...[
      SheetAction(
        icon: Icons.visibility_off_outlined,
        label: l10n.hidePost,
        onSelected: () => hidePost(context, post),
      ),
      SheetAction(
        icon: Icons.flag_outlined,
        label: l10n.report,
        onSelected: () => reportContent(
          context,
          location: post.location,
          postId: post.id,
        ),
      ),
    ],
  ];
}

SheetAction savedAction(BuildContext context, Post post) {
  final isSaved = context.read<SavedPostsCubit>().state.isSaved(post.id);
  return SheetAction(
    icon: isSaved
        ? Icons.download_done_rounded
        : Icons.download_for_offline_outlined,
    label: isSaved ? context.l10n.savedRemove : context.l10n.saveOffline,
    onSelected: () => toggleSaved(context, post),
  );
}

SheetAction bookmarkAction(BuildContext context, Post post) {
  final interactions = context.read<InteractionsCubit>();
  final isBookmarked = interactions.state.isBookmarked(
    post.id,
    original: post.isBookmarked,
  );
  return SheetAction(
    icon: isBookmarked
        ? Icons.bookmark_remove_outlined
        : Icons.bookmark_add_outlined,
    label: isBookmarked
        ? context.l10n.bookmarkRemove
        : context.l10n.bookmarkAdd,
    onSelected: () => interactions.setBookmarked(
      DocumentKind.post,
      post.id,
      isBookmarked: !isBookmarked,
    ),
  );
}

/// Keeps a post for offline reading, or lets it go.
void toggleSaved(BuildContext context, Post post) {
  final cubit = context.read<SavedPostsCubit>();
  if (cubit.state.isSaved(post.id)) {
    unawaited(cubit.remove(post.id));
    context.showMessage(
      context.l10n.savedRemoved,
      action: SnackBarAction(
        label: context.l10n.undo,
        onPressed: () => cubit.save(post.id),
      ),
    );
  } else {
    unawaited(cubit.save(post.id));
    context.showMessage(context.l10n.savedForOffline);
  }
}

void hidePost(BuildContext context, Post post) {
  if (context.requireAccount() == null) return;
  final interactions = context.read<InteractionsCubit>();
  unawaited(interactions.setHidden(post.id, isHidden: true));
  context.showMessage(
    context.l10n.postHidden,
    action: SnackBarAction(
      label: context.l10n.undo,
      onPressed: () => interactions.setHidden(post.id, isHidden: false),
    ),
  );
}

class _PostPeek extends StatelessWidget {
  const _PostPeek(this.post);

  final Post post;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(post.title, style: theme.textTheme.headlineSmall),
          if (post.excerpt.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            ClippedContent(
              maxHeight: 220,
              child: Text(
                post.excerpt,
                style: ContentTheme.of(context).small.body,
              ),
            ),
          ],
          if (post.tags.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.xs + 2,
              runSpacing: AppSpacing.xs + 2,
              children: [
                for (final tag in post.tags.take(6))
                  ActionChip(
                    label: Text(tag.name),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    onPressed: () {
                      Navigator.pop(context);
                      unawaited(context.push(tag.location));
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
