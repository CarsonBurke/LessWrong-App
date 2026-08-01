import 'package:flutter/material.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/post/models/models.dart';
import 'package:lesswrong_app/post/widgets/karma_badge.dart';
import 'package:lesswrong_app/theme/theme.dart';

/// One post in the feed: karma badge, title and a line of metadata.
class PostListTile extends StatelessWidget {
  const PostListTile({required this.post, required this.onTap, super.key});

  final Post post;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    final metadata = <String>[
      if (post.authorName.isNotEmpty) post.authorName,
      if (post.postedAt != null) l10n.timeAgo(post.postedAt!),
      l10n.postCommentCount(post.commentCount),
      if (post.readingTimeMinutes != null)
        l10n.postReadingTime(post.readingTimeMinutes!),
    ].join('  ·  ');

    return ListTile(
      onTap: onTap,
      leading: KarmaBadge(score: post.baseScore),
      title: Text(post.title, style: theme.textTheme.titleMedium),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Text(
          metadata,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall,
        ),
      ),
    );
  }
}
