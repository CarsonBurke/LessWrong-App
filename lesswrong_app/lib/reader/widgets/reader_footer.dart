import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/review/widgets/review_card.dart';
import 'package:lesswrong_app/subscriptions/widgets/follow_button.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/topics/widgets/post_topics_sheet.dart';
import 'package:lesswrong_app/voting/voting.dart';
import 'package:material_ui/material_ui.dart';

/// What comes after the last line of a post: judge it, share it, and find
/// somewhere to go next.
class ReaderFooter extends StatelessWidget {
  const ReaderFooter(
    this.detail, {
    required this.onWriteReview,
    required this.onTopicAdded,
    this.sequenceId,
    super.key,
  });

  final PostDetail detail;
  final String? sequenceId;
  final void Function(AnnualReview review) onWriteReview;
  final VoidCallback onTopicAdded;

  @override
  Widget build(BuildContext context) {
    final post = detail.post;
    final sequence = detail.sequence;
    final author = post.author;
    final guidelines = detail.moderationGuidelinesHtml;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (post.tags.isNotEmpty || context.watchAccountId() != null)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.readingGutter,
              ),
              child: Wrap(
                spacing: AppSpacing.sm,
                children: [
                  for (final tag in post.tags)
                    ActionChip(
                      label: Text(tag.name),
                      onPressed: () => context.push(tag.location),
                    ),
                  ActionChip(
                    avatar: Icon(
                      post.tags.isEmpty
                          ? Icons.add_rounded
                          : Icons.thumbs_up_down_outlined,
                      size: 18,
                    ),
                    label: Text(
                      post.tags.isEmpty
                          ? context.l10n.topicAdd
                          : context.l10n.topicsJudge,
                    ),
                    onPressed: () => showPostTopics(
                      context,
                      post.id,
                      onAdded: onTopicAdded,
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              children: [
                VoteControl(
                  kind: DocumentKind.post,
                  id: post.id,
                  votes: post.votes,
                  size: 48,
                ),
                const SizedBox(width: AppSpacing.sm),
                if (post.votes.hasReactions)
                  Expanded(
                    child: ReactionBar(
                      kind: DocumentKind.post,
                      id: post.id,
                      votes: post.votes,
                    ),
                  )
                else
                  const Spacer(),
                IconButton(
                  tooltip: context.l10n.share,
                  icon: const Icon(Icons.share_outlined),
                  onPressed: () =>
                      shareLocation(post.location, title: post.title),
                ),
              ],
            ),
          ),
          ReviewCard(post, onWrite: onWriteReview),
          if (detail.next != null || detail.previous != null)
            _SequenceNavigation(
              detail: detail,
              sequenceId: sequenceId ?? sequence?.id,
            ),
          if (author != null) _AuthorCard(author),
          _LinkingPosts(post.id),
          if (guidelines.isNotEmpty)
            ExpansionTile(
              title: Text(context.l10n.moderationGuidelines),
              shape: const Border(),
              childrenPadding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              children: [ContentView(guidelines)],
            ),
          const SizedBox(height: AppSpacing.lg),
        ],
      ),
    );
  }
}

class _AuthorCard extends StatelessWidget {
  const _AuthorCard(this.author);

  final UserBrief author;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.fromLTRB(
      AppSpacing.readingGutter,
      AppSpacing.xs,
      AppSpacing.md,
      AppSpacing.xs,
    ),
    title: Text(author.displayName),
    subtitle: Text(context.l10n.postKarma(author.karma)),
    trailing: FollowButton(SubscriptionKind.userActivity.to(author.id)),
    onTap: () => context.push(author.location),
  );
}

/// The neighbours in the sequence, with the way forward given most room.
class _SequenceNavigation extends StatelessWidget {
  const _SequenceNavigation({required this.detail, required this.sequenceId});

  final PostDetail detail;
  final String? sequenceId;

  void _open(BuildContext context, Post post) {
    final location = sequenceId == null
        ? post.location
        : '/s/$sequenceId/p/${post.id}';
    // Reading on is one journey: back leads out of the sequence, not through
    // every post of it.
    context.pushReplacement(location, extra: post);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final next = detail.next;
    final previous = detail.previous;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (next != null)
            Card(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.6),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm,
                ),
                title: Text(
                  l10n.sequenceNext,
                  style: theme.textTheme.labelMedium,
                ),
                subtitle: Text(next.title, style: theme.textTheme.titleMedium),
                trailing: const Icon(Icons.arrow_forward_rounded),
                onTap: () => _open(context, next),
              ),
            ),
          if (previous != null)
            ListTile(
              leading: const Icon(Icons.arrow_back_rounded, size: 20),
              title: Text(
                l10n.sequencePrevious,
                style: theme.textTheme.labelMedium,
              ),
              subtitle: Text(previous.title),
              onTap: () => _open(context, previous),
            ),
        ],
      ),
    );
  }
}

/// Posts that mention this one. Silent if there are none, or when offline.
class _LinkingPosts extends StatefulWidget {
  const _LinkingPosts(this.postId);

  final String postId;

  @override
  State<_LinkingPosts> createState() => _LinkingPostsState();
}

class _LinkingPostsState extends State<_LinkingPosts> {
  static const _limit = 20;

  List<Post> _posts = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final posts = await getIt<PostsRepository>().fetchFeed(
        PostFeed.linkingTo(widget.postId),
        limit: _limit,
      );
      if (mounted) setState(() => _posts = posts);
    } on ApiException {
      // A nice extra, not worth an error message.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_posts.isEmpty) return const SizedBox.shrink();
    return ExpansionTile(
      title: Text(context.l10n.linkingPosts(_posts.length)),
      shape: const Border(),
      children: [
        for (final post in _posts)
          ListTile(
            title: Text(
              post.title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            subtitle: Text(
              [
                ?post.author?.displayName,
                context.l10n.postKarma(post.votes.score),
              ].join('  ·  '),
            ),
            onTap: () => context.push(post.location, extra: post),
          ),
      ],
    );
  }
}
