import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

String searchIndexLabel(AppLocalizations l10n, SearchIndex index) =>
    switch (index) {
      SearchIndex.posts => l10n.posts,
      SearchIndex.comments => l10n.commentsTitle,
      SearchIndex.tags => l10n.exploreTopics,
      SearchIndex.users => l10n.people,
      SearchIndex.sequences => l10n.exploreSequences,
    };

/// One search result, with the words that matched picked out.
class SearchHitTile extends StatelessWidget {
  const SearchHitTile(
    this.hit, {
    required this.onTap,
    this.showKind = false,
    super.key,
  });

  final SearchHit hit;
  final VoidCallback onTap;
  final bool showKind;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    final date = hit.date;
    final details = [
      if (hit.author.isNotEmpty) hit.author,
      if (hit.index == SearchIndex.tags) ...[
        if (hit.score > 0) l10n.postCount(hit.score),
      ] else if (hit.index != SearchIndex.sequences)
        l10n.postKarma(hit.score),
      if (date != null && hit.index != SearchIndex.users)
        l10n.timeAgoShort(date),
    ];
    final icon = switch (hit.index) {
      SearchIndex.posts => Icons.article_outlined,
      SearchIndex.comments => Icons.mode_comment_outlined,
      SearchIndex.tags => Icons.tag_rounded,
      SearchIndex.users => Icons.person_outline_rounded,
      SearchIndex.sequences => Icons.collections_bookmark_outlined,
    };
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.md,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (showKind)
              Padding(
                padding: const EdgeInsets.only(top: 2, right: AppSpacing.md),
                child: Icon(
                  icon,
                  size: 18,
                  color: colors.onSurfaceVariant,
                  semanticLabel: searchIndexLabel(l10n, hit.index),
                ),
              ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (hit.title.isNotEmpty)
                    Text(hit.title, style: theme.textTheme.titleMedium),
                  if (hit.snippet.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            for (final run in hit.snippet)
                              TextSpan(
                                text: run.text,
                                style: run.isMatch
                                    ? TextStyle(
                                        color: colors.primary,
                                        fontWeight: FontWeight.w600,
                                      )
                                    : null,
                              ),
                          ],
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ),
                  if (details.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.xs),
                      child: Text(
                        details.join('  ·  '),
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
