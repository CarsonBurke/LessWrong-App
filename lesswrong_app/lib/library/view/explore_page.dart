import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/app/view/tab_reselection.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/library/widgets/cover_image.dart';
import 'package:lesswrong_app/library/widgets/sequence_tile.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Ways into the site other than what is new.
class ExplorePage extends StatefulWidget {
  const ExplorePage({super.key});

  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  final LibraryRepository _library = getIt<LibraryRepository>();
  final TagsRepository _tags = getIt<TagsRepository>();

  @override
  Widget build(BuildContext context) => ResourceProvider(
    watch: _library.watchContinueReading,
    child: ResourceProvider(
      watch: _library.watchCollections,
      child: ResourceProvider(
        watch: _library.watchCuratedSequences,
        child: ResourceProvider(
          watch: _tags.watchCore,
          child: const _Explore(),
        ),
      ),
    ),
  );
}

class _Explore extends StatefulWidget {
  const _Explore();

  @override
  State<_Explore> createState() => _ExploreState();
}

class _ExploreState extends State<_Explore> {
  final _scroll = ScrollController();
  bool _isVisible = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isVisible = TickerMode.valuesOf(context).enabled;
    if (isVisible == _isVisible) return;
    _isVisible = isVisible;
    // Whoever comes back has likely read something in the meantime.
    if (isVisible) unawaited(_load<ReadingInProgress>());
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load<T>() => context.read<ResourceCubit<List<T>>>().load();

  Future<void> _refresh() => Future.wait([
    _load<ReadingInProgress>(),
    _load<LibraryCollection>(),
    _load<SequenceBrief>(),
    _load<TagBrief>(),
  ]);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isSignedIn = context.watchAccountId() != null;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ScrollsToTopOnReselect(
          controller: _scroll,
          onAlreadyAtTop: _refresh,
          child: RefreshView(
            onRefresh: _refresh,
            child: ListView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
              children: [
                const _SearchField(),
                const _Destinations(),
                if (isSignedIn)
                  _Shelf<ReadingInProgress>(
                    title: l10n.exploreContinue,
                    itemBuilder: (context, item) => CoverCard(
                      title: item.title,
                      subtitle: item.nextPost.title,
                      imageId: item.imageId,
                      progress: item.total == 0 ? 0 : item.read / item.total,
                      onTap: () => context.push(item.location),
                    ),
                  ),
                _Shelf<LibraryCollection>(
                  title: l10n.exploreCollections,
                  itemBuilder: (context, collection) => CoverCard(
                    title: collection.title,
                    subtitle: l10n.postCount(collection.postCount),
                    imageId: collection.gridImageId,
                    progress: collection.postCount == 0
                        ? 0
                        : collection.readCount / collection.postCount,
                    onTap: () => context.push(collection.location),
                  ),
                ),
                _Shelf<SequenceBrief>(
                  title: l10n.exploreSequences,
                  onSeeAll: () => context.push('/sequences/community'),
                  itemBuilder: (_, sequence) => SequenceCard(sequence),
                ),
                const _CoreTopics(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Looks like a search field; opens the search page.
class _SearchField extends StatelessWidget {
  const _SearchField();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Material(
        color: theme.colorScheme.surfaceContainer,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/search'),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Row(
              children: [
                const SizedBox(width: AppSpacing.lg),
                Icon(
                  Icons.search_rounded,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    context.l10n.searchHint,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Destinations extends StatelessWidget {
  const _Destinations();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final now = DateTime.now();
    final review = AnnualReview.latest(now);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        children: [
          for (final (icon, label, location) in [
            if (review.acceptsVotesAt(now))
              (
                Icons.how_to_vote_outlined,
                l10n.reviewExplore('${review.year}'),
                review.location,
              ),
            (Icons.emoji_events_outlined, l10n.exploreBest, '/best'),
            (Icons.tag_rounded, l10n.exploreTopics, '/topics'),
            (Icons.help_outline_rounded, l10n.exploreQuestions, '/questions'),
            (Icons.event_outlined, l10n.exploreEvents, '/events'),
            (Icons.calendar_month_outlined, l10n.exploreArchive, '/archive'),
          ])
            ActionChip(
              avatar: Icon(icon, size: 18),
              label: Text(label),
              onPressed: () => context.push(location),
            ),
        ],
      ),
    );
  }
}

/// A titled row of cards. Takes no space if there is nothing to put on it.
class _Shelf<T> extends StatelessWidget {
  const _Shelf({
    required this.title,
    required this.itemBuilder,
    this.onSeeAll,
    super.key,
  });

  final String title;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<ResourceCubit<List<T>>, ResourceState<List<T>>>(
        builder: (context, state) {
          final items = state.data;
          final error = state.error;
          if (items == null && error != null) {
            return StaleNotice(
              error: error,
              onRetry: context.read<ResourceCubit<List<T>>>().load,
            );
          }
          if (items != null && items.isEmpty) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(title, onSeeAll: onSeeAll),
              CardRow(
                itemCount: items?.length ?? 3,
                itemBuilder: (context, index) => items == null
                    ? const SizedBox(width: 156, child: Card())
                    : itemBuilder(context, items[index]),
              ),
            ],
          );
        },
      );
}

class _CoreTopics extends StatelessWidget {
  const _CoreTopics();

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<ResourceCubit<List<TagBrief>>, ResourceState<List<TagBrief>>>(
        builder: (context, state) {
          final topics = state.data ?? const [];
          if (topics.isEmpty) return const SizedBox.shrink();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(
                context.l10n.exploreTopics,
                onSeeAll: () => context.push('/topics'),
              ),
              for (final topic in topics)
                ListTile(
                  title: Text(
                    topic.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  trailing: Text(
                    context.l10n.postCount(topic.postCount),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  onTap: () => context.push(topic.location),
                ),
            ],
          );
        },
      );
}
