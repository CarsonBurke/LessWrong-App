import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/review/widgets/review_vote_bar.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Asks whoever just read a post that is under review what they make of it.
/// Takes no space for any other post.
class ReviewCard extends StatelessWidget {
  const ReviewCard(this.post, {required this.onWrite, super.key});

  final Post post;

  /// Starts a review of the post.
  final void Function(AnnualReview review) onWrite;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final review = AnnualReview.latest(now);
    if (!review.acceptsVotesAt(now) || !review.includes(post)) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final userId = context.watchAccountId();
    final canVote =
        userId != null &&
        review.canVoteOn(
          post,
          userId: userId,
          joined: context.account?.joinedAt,
          now: now,
        );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.reviewTitle('${review.year}'),
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(l10n.reviewQuestion, style: theme.textTheme.titleMedium),
              if (canVote) ...[
                const SizedBox(height: AppSpacing.md),
                _Vote(
                  key: ValueKey(userId),
                  postId: post.id,
                  userId: userId,
                  year: review.year,
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  FilledButton.tonal(
                    onPressed: () => onWrite(review),
                    child: Text(l10n.reviewWrite),
                  ),
                  TextButton(
                    onPressed: () => context.push(review.location),
                    child: Text(l10n.reviewSeeAll),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The vote bar, once it is known how the user voted before.
class _Vote extends StatefulWidget {
  const _Vote({
    required this.postId,
    required this.userId,
    required this.year,
    super.key,
  });

  final String postId;
  final String userId;
  final int year;

  @override
  State<_Vote> createState() => _VoteState();
}

class _VoteState extends State<_Vote> {
  ReviewVote? _original;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final vote = await getIt<ReviewRepository>().fetchVote(
        widget.postId,
        userId: widget.userId,
      );
      if (mounted) setState(() => _original = vote);
    } on ApiException {
      // Shown as not voted; voting will bring up the error if it persists.
    }
  }

  @override
  Widget build(BuildContext context) => ReviewVoteBar(
    postId: widget.postId,
    year: widget.year,
    original: _original,
  );
}
