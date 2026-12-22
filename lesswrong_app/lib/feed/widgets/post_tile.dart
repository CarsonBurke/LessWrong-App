import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/content/widgets/content_image.dart';
import 'package:lesswrong_app/feed/post_actions.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/library/cubit/saved_posts_cubit.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/settings/cubit/settings_cubit.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:lesswrong_app/voting/widgets/karma_count.dart';
import 'package:lesswrong_app/widgets/comment_count.dart';
import 'package:material_ui/material_ui.dart';

/// A post in a list.
///
/// Tap to read, hold to preview. Swiping right keeps the post for offline
/// reading and swiping left hides it.
class PostTile extends StatelessWidget {
  const PostTile(
    this.post, {
    this.location,
    this.showExcerpt = true,
    this.isSwipeable = true,
    this.progress,
    this.profileId,
    super.key,
  });

  final Post post;

  /// Overrides where a tap leads, for posts opened as part of a sequence.
  final String? location;
  final bool showExcerpt;
  final bool isSwipeable;

  /// How far this device has read, from 0 to 1.
  final double? progress;

  /// Whose profile this is on. Naming them for each post would say nothing.
  final String? profileId;

  @override
  Widget build(BuildContext context) {
    final isHidden = context.select<InteractionsCubit, bool>(
      (cubit) => cubit.state.isHidden(post.id),
    );
    if (isHidden) return const SizedBox.shrink();
    final tile = InkWell(
      onTap: () => context.push(location ?? post.location, extra: post),
      onLongPress: () {
        HapticFeedback.selectionClick().ignore();
        unawaited(showPostActions(context, post));
      },
      child: _Content(
        post: post,
        showExcerpt: showExcerpt,
        progress: progress,
        profileId: profileId,
      ),
    );
    return isSwipeable ? _Swipe(post: post, child: tile) : tile;
  }
}

class _Content extends StatelessWidget {
  const _Content({
    required this.post,
    required this.showExcerpt,
    required this.progress,
    required this.profileId,
  });

  final Post post;
  final bool showExcerpt;
  final double? progress;
  final String? profileId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isRead = context.select<InteractionsCubit, bool>(
      (cubit) => cubit.state.isRead(post.id, original: post.isRead),
    );
    final (density, showImages) = context
        .select<SettingsCubit, (FeedDensity, bool)>(
          (settings) => (settings.state.density, settings.state.showImages),
        );
    final isCompact = density == FeedDensity.compact;
    final progress = this.progress;
    final imageUrl = post.imageUrl;
    final hasImage =
        showImages && !isCompact && imageUrl != null && !post.isEvent;

    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: isCompact ? AppSpacing.md : AppSpacing.lg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    PostTitle(post, isRead: isRead),
                    if (showExcerpt && !isCompact && post.excerpt.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xs + 2),
                        child: Text(
                          post.excerpt,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                            height: 1.4,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (hasImage)
                Padding(
                  padding: const EdgeInsets.only(left: AppSpacing.md),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppSpacing.sm),
                    child: SizedBox.square(
                      dimension: 72,
                      child: ContentNetworkImage(
                        url: imageUrl,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          PostMeta(post, profileId: profileId),
          if (progress != null && progress > 0.02)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: LinearProgressIndicator(
                value: progress.clamp(0, 1),
                minHeight: 2,
                backgroundColor: colors.outlineVariant,
              ),
            ),
        ],
      ),
    );
  }
}

/// A title with small marks for what kind of post it is. Titles already read
/// are lighter.
class PostTitle extends StatelessWidget {
  const PostTitle(this.post, {this.isRead = false, this.style, super.key});

  final Post post;
  final bool isRead;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final style = this.style ?? theme.textTheme.titleMedium!;
    final (icon, label) = switch (post) {
      Post(isDraft: true) => (Icons.edit_note_rounded, l10n.draft),
      Post(isCurated: true) => (Icons.star_rounded, l10n.postsTabCurated),
      Post(isQuestion: true) => (Icons.help_outline_rounded, l10n.question),
      Post(isEvent: true) => (Icons.event_rounded, l10n.event),
      Post(isLinkPost: true) => (Icons.link_rounded, l10n.linkPost),
      _ => (null, null),
    };
    return Text.rich(
      TextSpan(
        children: [
          if (icon != null)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(right: AppSpacing.xs),
                child: Icon(
                  icon,
                  size: style.fontSize! * 0.95,
                  color: theme.colorScheme.primary,
                  semanticLabel: label,
                ),
              ),
            ),
          TextSpan(text: post.title),
        ],
      ),
      style: style.copyWith(
        color: isRead ? theme.colorScheme.onSurfaceVariant : null,
        fontWeight: isRead ? FontWeight.w400 : null,
      ),
    );
  }
}

/// Karma, author, age, length and comments, in that order of interest.
class PostMeta extends StatelessWidget {
  const PostMeta(this.post, {this.profileId, super.key});

  /// How much of the line is for more than the names of the authors. They get
  /// what the rest leaves them, and at least the remainder.
  static const _maxForRest = 0.7;
  static const _separator = '  ·  ';

  final Post post;
  final String? profileId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final style = theme.textTheme.bodySmall!;
    final votes = context.select<InteractionsCubit, Votes>(
      (cubit) => cubit.state.votesOf(post.id, post.votes),
    );
    final isSaved = context.select<SavedPostsCubit, bool>(
      (cubit) => cubit.state.isSaved(post.id),
    );
    final event = post.event;
    final posted = post.postedAt;
    final readMinutes = post.readMinutes;
    // Remembered posts and drafts have no statistics to show.
    final hasStats = posted != null && !post.isDraft;
    final byline = [
      if (post.author == null) l10n.authorHidden,
      for (final author in [?post.author, ...post.coauthors])
        if (author.id != profileId) author.displayName,
    ].join(', ');
    final details = [
      if (event == null && posted != null) l10n.timeAgoShort(posted),
      if (event == null && readMinutes != null && readMinutes > 0)
        l10n.postMinutes(readMinutes),
    ];
    Widget text(Iterable<String> parts) => Text(
      parts.where((part) => part.isNotEmpty).join(_separator),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
    return Row(
      children: [
        if (hasStats) ...[
          KarmaCount(votes, isProminent: true),
          const SizedBox(width: AppSpacing.sm),
        ],
        Expanded(
          child: event != null
              ? text([
                  l10n.eventStart(event),
                  if (event.isOnline)
                    l10n.online
                  else if (event.location.isNotEmpty)
                    event.location
                  else
                    byline,
                ])
              : byline.isEmpty || details.isEmpty
              ? text([byline, ...details])
              // Long names give way to the rest, instead of pushing it out.
              : LayoutBuilder(
                  builder: (context, constraints) => Row(
                    children: [
                      Flexible(child: text([byline])),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: constraints.maxWidth * _maxForRest,
                        ),
                        child: Text(
                          _separator + details.join(_separator),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: style,
                        ),
                      ),
                    ],
                  ),
                ),
        ),
        if (isSaved)
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.sm),
            child: Icon(
              Icons.download_done_rounded,
              size: 14,
              applyTextScaling: true,
              color: theme.colorScheme.primary,
              semanticLabel: l10n.savedForOffline,
            ),
          ),
        if (hasStats && post.commentCount > 0) ...[
          const SizedBox(width: AppSpacing.md),
          CommentCount(
            post.commentCount,
            semanticsLabel: l10n.postCommentCount(post.commentCount),
            hasNew: post.hasNewComments,
          ),
        ],
      ],
    );
  }
}

class _Swipe extends StatelessWidget {
  const _Swipe({required this.post, required this.child});

  final Post post;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final canHide = context.watchAccountId() != null;
    Widget background(IconData icon, Alignment alignment, Color color) =>
        ColoredBox(
          color: color,
          child: Align(
            alignment: alignment,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
              child: Icon(icon, color: colors.onSurface),
            ),
          ),
        );
    return Dismissible(
      key: ValueKey('swipe-${post.id}'),
      direction: canHide
          ? DismissDirection.horizontal
          : DismissDirection.startToEnd,
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.25,
        DismissDirection.endToStart: 0.4,
      },
      background: background(
        Icons.download_for_offline_outlined,
        Alignment.centerLeft,
        colors.primaryContainer,
      ),
      secondaryBackground: background(
        Icons.visibility_off_outlined,
        Alignment.centerRight,
        colors.surfaceContainerHigh,
      ),
      confirmDismiss: (direction) async {
        HapticFeedback.lightImpact().ignore();
        if (direction == DismissDirection.endToStart) {
          hidePost(context, post);
        } else {
          toggleSaved(context, post);
        }
        // Hiding is state, not removal, so that it can be undone.
        return false;
      },
      child: child,
    );
  }
}
