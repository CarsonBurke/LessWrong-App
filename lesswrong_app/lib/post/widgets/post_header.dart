import 'package:flutter/material.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/post/models/models.dart';
import 'package:lesswrong_app/theme/theme.dart';

/// Title, byline and headline statistics for a post.
class PostHeader extends StatelessWidget {
  const PostHeader({required this.post, super.key});

  final Post post;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    final byline = [
      if (post.authorName.isNotEmpty) l10n.postByAuthor(post.authorName),
      if (post.postedAt != null) l10n.timeAgo(post.postedAt!),
      if (post.readingTimeMinutes != null)
        l10n.postReadingTime(post.readingTimeMinutes!),
    ].join('  ·  ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(post.title, style: theme.textTheme.headlineMedium),
        if (byline.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(byline, style: theme.textTheme.bodySmall),
        ],
        const SizedBox(height: AppSpacing.lg),
        Wrap(
          spacing: AppSpacing.xl,
          runSpacing: AppSpacing.md,
          children: [
            _Stat(value: post.baseScore, caption: l10n.postStatKarma),
            _Stat(value: post.voteCount, caption: l10n.postStatVotes),
            _Stat(value: post.commentCount, caption: l10n.postStatComments),
            _Stat(value: post.wordCount, caption: l10n.postStatWords),
          ],
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.caption});

  final int value;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Semantics(
      label: '$value $caption',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$value', style: theme.textTheme.titleSmall),
          Text(caption, style: theme.textTheme.labelSmall),
        ],
      ),
    );
  }
}
