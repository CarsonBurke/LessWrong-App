import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/library/widgets/banner_app_bar.dart';
import 'package:lesswrong_app/library/widgets/post_link_tile.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// One of the site's books: Rationality: A-Z, the Codex and so on.
class CollectionPage extends StatelessWidget {
  const CollectionPage(this.slug, {super.key});

  final String slug;

  @override
  Widget build(BuildContext context) => ResourceProvider<LibraryCollection>(
    watch: () => getIt<LibraryRepository>().watchCollection(slug),
    child: Builder(
      builder: (context) {
        final collection = context
            .watch<ResourceCubit<LibraryCollection>>()
            .state
            .data;
        return Scaffold(
          body: ResourceView<LibraryCollection>(
            header: [
              BannerAppBar(
                title: collection?.title ?? '',
                imageId: collection?.gridImageId,
              ),
            ],
            builder: (context, collection) => [
              SliverReadableWidth(
                sliver: SliverToBoxAdapter(child: _Introduction(collection)),
              ),
              for (final book in collection.books)
                SliverReadableWidth(sliver: _BookSliver(book)),
              const SliverToBoxAdapter(
                child: SizedBox(height: AppSpacing.xxl * 2),
              ),
            ],
          ),
        );
      },
    ),
  );
}

class _Introduction extends StatelessWidget {
  const _Introduction(this.collection);

  final LibraryCollection collection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final read = context.watch<InteractionsCubit>().state;
    final entries = [
      for (final book in collection.books) ...[
        for (final post in book.posts) (post, post.location),
        for (final sequence in book.sequences)
          for (final post in sequence.posts)
            (post, '/s/${sequence.brief.id}/p/${post.id}'),
      ],
    ];
    bool isRead((Post, String) entry) =>
        read.isRead(entry.$1.id, original: entry.$1.isRead);
    final readCount = entries.where(isRead).length;
    final next = entries.where((entry) => !isRead(entry)).firstOrNull;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(collection.title, style: theme.textTheme.headlineMedium),
          if (collection.html.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.md),
            ExpandableContent(collection.html),
          ],
          const SizedBox(height: AppSpacing.md),
          Text(
            l10n.readProgress(readCount, entries.length),
            style: theme.textTheme.bodySmall,
          ),
          if (next != null) ...[
            const SizedBox(height: AppSpacing.md),
            FilledButton.icon(
              icon: const Icon(Icons.menu_book_rounded),
              label: Text(
                readCount == 0 ? l10n.startReading : l10n.keepReading,
              ),
              onPressed: () => unawaited(context.push(next.$2, extra: next.$1)),
            ),
          ],
        ],
      ),
    );
  }
}

class _BookSliver extends StatelessWidget {
  const _BookSliver(this.book);

  final Book book;

  @override
  Widget build(BuildContext context) => SliverList.list(
    children: [
      if (book.title.isNotEmpty) SectionHeader(book.title),
      if (book.html.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: ExpandableContent(book.html, maxHeight: 90),
        ),
      for (final post in book.posts) PostLinkTile(post),
      for (final sequence in book.sequences) _SequenceSection(sequence),
    ],
  );
}

/// A sequence that unfolds in place, since these books run to hundreds of
/// posts.
class _SequenceSection extends StatelessWidget {
  const _SequenceSection(this.sequence);

  final SequenceDetail sequence;

  @override
  Widget build(BuildContext context) {
    final read = context.watch<InteractionsCubit>().state;
    final posts = sequence.posts.toList();
    final readCount = posts
        .where((post) => read.isRead(post.id, original: post.isRead))
        .length;
    return ExpansionTile(
      key: PageStorageKey(sequence.brief.id),
      shape: const Border(),
      title: Text(
        sequence.brief.title,
        style: Theme.of(context).textTheme.titleMedium,
      ),
      subtitle: Text(context.l10n.readProgress(readCount, posts.length)),
      children: [
        for (final post in posts)
          PostLinkTile(
            post,
            location: '/s/${sequence.brief.id}/p/${post.id}',
            indent: AppSpacing.sm,
          ),
      ],
    );
  }
}
