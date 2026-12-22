import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/feed/widgets/feed_sliver.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/library/widgets/banner_app_bar.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/settings/topic_filters.dart';
import 'package:lesswrong_app/subscriptions/widgets/follow_button.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// A topic: its wiki article, and the posts about it.
class TopicPage extends StatefulWidget {
  const TopicPage(this.slug, {this.lens, super.key});

  final String slug;

  /// The slug of the lens to open at.
  final String? lens;

  @override
  State<TopicPage> createState() => _TopicPageState();
}

class _TopicPageState extends State<TopicPage> {
  PostSort _sort = PostSort.relevance;

  @override
  Widget build(BuildContext context) => ResourceProvider<WikiPage>(
    watch: () => getIt<TagsRepository>().watchPage(widget.slug),
    child: Builder(
      builder: (context) {
        final l10n = context.l10n;
        final page = context.watch<ResourceCubit<WikiPage>>().state.data;
        return Scaffold(
          body: ResourceView<WikiPage>(
            header: [
              BannerAppBar(
                title: page?.tag.name ?? '',
                imageId: page?.bannerImageId,
                actions: [
                  if (page != null) ...[
                    IconButton(
                      tooltip: l10n.discussion,
                      icon: const Icon(Icons.forum_outlined),
                      onPressed: () => context.push(
                        '${page.tag.location}/discussion',
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.share,
                      icon: const Icon(Icons.share_outlined),
                      onPressed: () => shareLocation(
                        page.tag.location,
                        title: page.tag.name,
                      ),
                    ),
                  ],
                ],
              ),
            ],
            builder: (context, page) => [
              SliverReadableWidth(
                sliver: SliverToBoxAdapter(
                  child: _Introduction(page, lens: widget.lens ?? page.openAt),
                ),
              ),
              if (!page.isWikiOnly) ...[
                SliverReadableWidth(
                  sliver: SliverToBoxAdapter(
                    child: FeedSortHeader(
                      title: l10n.postCount(page.tag.postCount),
                      options: PostSort.values,
                      selected: _sort,
                      onSelected: (sort) => setState(() => _sort = sort),
                    ),
                  ),
                ),
                FeedSliver<WikiPage>(
                  PostFeed.withTag(page.tag.id, page.tag.name, sort: _sort),
                ),
              ] else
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
  const _Introduction(this.page, {required this.lens});

  final WikiPage page;
  final String? lens;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parent = page.parent;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (parent != null)
            InkWell(
              onTap: () => context.push(parent.location),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.subdirectory_arrow_left_rounded,
                      size: 16,
                      applyTextScaling: true,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Flexible(
                      child: Text(
                        parent.name,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Text(page.tag.name, style: theme.textTheme.headlineMedium),
          if (!page.isWikiOnly) ...[
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                FollowButton(SubscriptionKind.tagPosts.to(page.tag.id)),
                _WeightButton(page.tag),
              ],
            ),
          ],
          if (page.lenses.isNotEmpty)
            _Lenses(page, initialSlug: lens)
          else if (page.html.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            _Article(page.html, isWhole: page.isWikiOnly),
          ],
          if (page.subTags.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(
              context.l10n.topicSubtopics,
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final tag in page.subTags)
                  ActionChip(
                    label: Text(tag.name),
                    onPressed: () => context.push(tag.location),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Article extends StatelessWidget {
  const _Article(this.html, {required this.isWhole});

  final String html;

  /// On a topic the posts are the point; on a wiki page, the article.
  final bool isWhole;

  @override
  Widget build(BuildContext context) => isWhole
      ? SelectionArea(child: ContentView(html))
      : ExpandableContent(html);
}

/// A choice between the page's articles, and the chosen one.
class _Lenses extends StatefulWidget {
  const _Lenses(this.page, {required this.initialSlug});

  final WikiPage page;
  final String? initialSlug;

  @override
  State<_Lenses> createState() => _LensesState();
}

class _LensesState extends State<_Lenses> {
  /// `null` for the page's own article.
  late String? _slug = widget.initialSlug;

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final selected = page.lenses
        .where((lens) => lens.slug == _slug)
        .firstOrNull;
    final options = <WikiLens?>[null, ...page.lenses];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.md),
        ChoiceBar<int>(
          padding: EdgeInsets.zero,
          options: options.indexed.map((option) => option.$1),
          selected: options.indexOf(selected),
          label: (index) =>
              Text(options[index]?.label ?? context.l10n.wikiMainLens),
          onSelected: (index) => setState(() => _slug = options[index]?.slug),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (selected == null)
          _Article(page.html, isWhole: page.isWikiOnly)
        else
          ResourceProvider<String>(
            key: ValueKey(selected.id),
            watch: () => getIt<TagsRepository>().watchLens(selected.id),
            child: BlocBuilder<ResourceCubit<String>, ResourceState<String>>(
              builder: (context, state) => switch (state) {
                ResourceState(data: final html?) => _Article(
                  html,
                  isWhole: page.isWikiOnly,
                ),
                ResourceState(error: final error?) => AppErrorView(
                  error: error,
                  onRetry: context.read<ResourceCubit<String>>().load,
                ),
                _ => const Padding(
                  padding: EdgeInsets.all(AppSpacing.xxl),
                  child: Center(child: BrandedProgressIndicator()),
                ),
              },
            ),
          ),
      ],
    );
  }
}

/// How much of this topic to show on the frontpage.
class _WeightButton extends StatelessWidget {
  const _WeightButton(this.tag);

  final TagBrief tag;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final weight = context.watchFilters().weightOf(tag.id);
    return OutlinedButton.icon(
      icon: const Icon(Icons.tune_rounded, size: 18),
      label: Text(l10n.weightOnFrontpage(topicWeightLabel(l10n, weight))),
      onPressed: () => unawaited(
        showTopicWeightSheet(
          context,
          title: tag.name,
          selected: weight,
          onSelected: (weight) => context.updateFilters(
            (filters) => filters.withTopic(tag.id, tag.name, weight),
          ),
        ),
      ),
    );
  }
}
