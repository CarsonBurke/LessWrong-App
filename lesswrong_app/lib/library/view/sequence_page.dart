import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/library/cubit/saved_posts_cubit.dart';
import 'package:lesswrong_app/library/widgets/banner_app_bar.dart';
import 'package:lesswrong_app/library/widgets/post_link_tile.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/subscriptions/widgets/follow_button.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// A sequence's table of contents.
class SequencePage extends StatelessWidget {
  const SequencePage(this.sequenceId, {super.key});

  final String sequenceId;

  @override
  Widget build(BuildContext context) => ResourceProvider<SequenceDetail>(
    watch: () => getIt<LibraryRepository>().watchSequence(sequenceId),
    child: Builder(
      builder: (context) {
        final detail = context
            .watch<ResourceCubit<SequenceDetail>>()
            .state
            .data;
        final brief = detail?.brief;
        return Scaffold(
          body: ResourceView<SequenceDetail>(
            header: [
              BannerAppBar(
                title: brief?.title ?? '',
                imageId: brief?.bannerImageId ?? brief?.gridImageId,
                actions: [
                  if (detail != null) ...[
                    IconButton(
                      tooltip: context.l10n.saveOffline,
                      icon: const Icon(Icons.download_for_offline_outlined),
                      onPressed: () => _saveAll(context, detail),
                    ),
                    IconButton(
                      tooltip: context.l10n.share,
                      icon: const Icon(Icons.share_outlined),
                      onPressed: () => shareLocation(
                        detail.brief.location,
                        title: detail.brief.title,
                      ),
                    ),
                  ],
                ],
              ),
            ],
            builder: (context, detail) => [
              SliverReadableWidth(
                sliver: SliverToBoxAdapter(child: _Introduction(detail)),
              ),
              for (final chapter in detail.chapters)
                SliverReadableWidth(
                  sliver: SliverList.list(
                    children: [
                      if (chapter.title.isNotEmpty)
                        SectionHeader(chapter.title),
                      if (chapter.html.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                          ),
                          child: ContentView(chapter.html),
                        ),
                      for (final post in chapter.posts)
                        PostLinkTile(
                          post,
                          location: '/s/$sequenceId/p/${post.id}',
                        ),
                    ],
                  ),
                ),
              const SliverToBoxAdapter(
                child: SizedBox(height: AppSpacing.xxl * 2),
              ),
            ],
          ),
        );
      },
    ),
  );

  /// One at a time, to go easy on both the phone and the site.
  Future<void> _saveAll(BuildContext context, SequenceDetail detail) async {
    final saved = context.read<SavedPostsCubit>();
    final posts = detail.posts
        .where((post) => !saved.state.isSaved(post.id))
        .toList();
    context.showMessage(context.l10n.savingPosts(posts.length));
    for (final post in posts) {
      await saved.save(post.id);
      // Offline or throttled: the rest would fail the same way.
      if (saved.state.failure != null) return;
    }
  }
}

class _Introduction extends StatelessWidget {
  const _Introduction(this.detail);

  final SequenceDetail detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final author = detail.brief.author;
    final read = context.watch<InteractionsCubit>().state;
    final posts = detail.posts.toList();
    bool isRead(Post post) => read.isRead(post.id, original: post.isRead);
    final readCount = posts.where(isRead).length;
    final next = posts.where((post) => !isRead(post)).firstOrNull;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(detail.brief.title, style: theme.textTheme.headlineMedium),
          const SizedBox(height: AppSpacing.xs),
          Row(
            children: [
              Expanded(
                child: author == null
                    ? const SizedBox.shrink()
                    : InkWell(
                        onTap: () => context.push(author.location),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: AppSpacing.sm,
                          ),
                          child: Text(
                            author.displayName,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ),
              ),
              FollowButton(SubscriptionKind.sequencePosts.to(detail.brief.id)),
            ],
          ),
          if (detail.html.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            ExpandableContent(detail.html),
          ],
          if (posts.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            LinearProgressIndicator(
              value: readCount / posts.length,
              minHeight: 4,
              borderRadius: BorderRadius.circular(2),
              backgroundColor: theme.colorScheme.outlineVariant,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              l10n.readProgress(readCount, posts.length),
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (next != null) ...[
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              icon: const Icon(Icons.menu_book_rounded),
              label: Text(
                readCount == 0 ? l10n.startReading : l10n.keepReading,
              ),
              onPressed: () => unawaited(
                context.push(
                  '/s/${detail.brief.id}/p/${next.id}',
                  extra: next,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
