import 'package:lesswrong_app/feed/widgets/post_tile.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// A page by page list of the posts in [feed].
PagedCubit<Post> pagedFeed(PostFeed feed, {int pageSize = 25}) {
  final posts = getIt<PostsRepository>();
  return PagedCubit(
    firstPage: (limit) => posts.watchFeed(feed, limit: limit),
    nextPage: (offset, limit) =>
        posts.fetchFeed(feed, offset: offset, limit: limit),
    idOf: (post) => post.id,
    pageSize: pageSize,
  );
}

/// The posts of [feed] as part of a page about something else, a [P], which
/// they are refreshed along with.
class FeedSliver<P> extends StatelessWidget {
  FeedSliver(
    this.feed, {
    this.emptyTitle,
    this.isInline = false,
    this.profileId,
  }) : super(key: ValueKey(feed));

  final PostFeed feed;
  final String? emptyTitle;
  final bool isInline;

  /// Whose profile this is on, if it is.
  final String? profileId;

  @override
  Widget build(BuildContext context) => PagedProvider(
    create: () => pagedFeed(feed),
    child: ReloadsWith<P, Post>(
      child: SliverReadableWidth(
        sliver: PagedSliver<Post>(
          emptyTitle: emptyTitle,
          isInline: isInline,
          // The post that holds somebody's quick takes is not one to read.
          where: (post) => !post.isShortform,
          itemBuilder: (_, post) => PostTile(
            post,
            key: ValueKey(post.id),
            profileId: profileId,
          ),
        ),
      ),
    ),
  );
}

String postSortLabel(AppLocalizations l10n, PostSort sort) => switch (sort) {
  PostSort.relevance => l10n.sortRelevance,
  PostSort.magic => l10n.sortMagic,
  PostSort.top => l10n.sortTop,
  PostSort.recent => l10n.sortNewest,
  PostSort.oldest => l10n.sortOldest,
  PostSort.recentComments => l10n.sortRecentReplies,
};

/// Introduces a list of posts and lets the reader reorder it.
class FeedSortHeader extends StatelessWidget {
  const FeedSortHeader({
    required this.title,
    required this.options,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final String title;
  final List<PostSort> options;
  final PostSort selected;
  final ValueChanged<PostSort> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.sm,
        top: AppSpacing.md,
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: theme.textTheme.titleLarge),
            ),
          ),
          SortMenu(
            options: options,
            selected: selected,
            label: (sort) => postSortLabel(l10n, sort),
            onSelected: onSelected,
          ),
        ],
      ),
    );
  }
}
