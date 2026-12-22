import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/content/image_cache.dart';
import 'package:lesswrong_app/content/image_urls.dart';
import 'package:lesswrong_app/feed/post_actions.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// The posts that held up best, as voted on a year or more later.
class BestPage extends StatefulWidget {
  const BestPage({super.key});

  @override
  State<BestPage> createState() => _BestPageState();
}

class _BestPageState extends State<BestPage> {
  int? _year;
  String? _category;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ResourceProvider<List<ReviewWinner>>(
      watch: getIt<LibraryRepository>().watchReviewWinners,
      child: ResourceView<List<ReviewWinner>>(
        header: [
          SliverAppBar(
            pinned: true,
            title: Text(context.l10n.exploreBest),
          ),
        ],
        builder: (context, winners) {
          final years = {for (final winner in winners) winner.year}.toList()
            ..sort((a, b) => b.compareTo(a));
          final categories = {
            for (final winner in winners) winner.category,
          }.where((category) => category.isNotEmpty).toList()..sort();
          final shown =
              winners
                  .where(
                    (winner) =>
                        (_year == null || winner.year == _year) &&
                        (_category == null || winner.category == _category),
                  )
                  .toList()
                ..sort(
                  (a, b) => a.ranking != b.ranking
                      ? a.ranking.compareTo(b.ranking)
                      : b.year.compareTo(a.year),
                );
          return [
            SliverToBoxAdapter(
              child: Column(
                children: [
                  ChoiceBar(
                    options: years,
                    selected: _year,
                    label: (year) => Text('$year'),
                    onSelected: (year) => setState(
                      () => _year = year == _year ? null : year,
                    ),
                  ),
                  ChoiceBar(
                    options: categories,
                    selected: _category,
                    label: (category) => Text(_capitalised(category)),
                    onSelected: (category) => setState(
                      () => _category = category == _category ? null : category,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.xxl,
              ),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                  // Larger text needs larger cards.
                  maxCrossAxisExtent: MediaQuery.textScalerOf(
                    context,
                  ).scale(240),
                  mainAxisSpacing: AppSpacing.md,
                  crossAxisSpacing: AppSpacing.md,
                  childAspectRatio: 0.82,
                ),
                itemCount: shown.length,
                itemBuilder: (_, index) => _WinnerCard(shown[index]),
              ),
            ),
          ];
        },
      ),
    ),
  );

  /// "ai safety" to "AI safety".
  static String _capitalised(String text) => text.startsWith('ai ')
      ? 'AI ${text.substring(3)}'
      : text[0].toUpperCase() + text.substring(1);
}

class _WinnerCard extends StatelessWidget {
  const _WinnerCard(this.winner);

  final ReviewWinner winner;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final post = winner.post;
    final artUrl = winner.artUrl;
    final isRead = context.select<InteractionsCubit, bool>(
      (cubit) => cubit.state.isRead(post.id, original: post.isRead),
    );
    return Card(
      child: InkWell(
        onTap: () => context.push(post.location, extra: post),
        onLongPress: () => showPostActions(context, post),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (artUrl != null)
              CachedNetworkImage(
                imageUrl: sizedImageUrl(artUrl, 640),
                cacheManager: ContentImageCache(),
                fit: BoxFit.cover,
                errorWidget: (_, _, _) => const SizedBox.shrink(),
              ),
            // The artwork varies from white to black, so the text brings its
            // own background.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black87],
                  stops: [0.25, 0.75],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: Text(
                      post.title,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '#${winner.ranking + 1} · ${winner.year}'
                    '${post.author == null ? '' : ' · '
                              '${post.author!.displayName}'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
            if (isRead)
              Positioned(
                top: AppSpacing.sm,
                right: AppSpacing.sm,
                child: Icon(
                  Icons.check_circle_rounded,
                  color: Colors.white,
                  semanticLabel: context.l10n.postRead,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
