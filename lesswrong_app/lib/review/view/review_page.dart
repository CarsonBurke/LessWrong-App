import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' as intl;
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/comment/widgets/comment_card.dart';
import 'package:lesswrong_app/compose/comment_composer.dart';
import 'package:lesswrong_app/feed/post_actions.dart';
import 'package:lesswrong_app/feed/widgets/post_tile.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/review/review_order.dart';
import 'package:lesswrong_app/review/widgets/review_vote_bar.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// The site's look back at the posts of one year: vote on them, and read what
/// others made of them.
class ReviewPage extends StatelessWidget {
  const ReviewPage(this.review, {super.key});

  final AnnualReview review;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final reviews = getIt<ReviewRepository>();
    final phase = review.phaseAt(DateTime.now());
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.reviewTitle('${review.year}')),
          bottom: TabBar(
            tabs: [
              Tab(text: l10n.reviewTabPosts),
              Tab(text: l10n.reviewTabReviews),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            KeptAlive(
              child: ResourceProvider<List<ReviewCandidate>>(
                watch: () => reviews.watchCandidates(review, phase),
                child: _Candidates(review: review, phase: phase),
              ),
            ),
            KeptAlive(
              child: PagedProvider<Comment>(
                create: () => PagedCubit(
                  firstPage: (limit) =>
                      reviews.watchReviews(review, limit: limit),
                  nextPage: (offset, limit) => reviews.fetchReviews(
                    review,
                    offset: offset,
                    limit: limit,
                  ),
                  idOf: (comment) => comment.id,
                  pageSize: 20,
                ),
                child: PagedView<Comment>(
                  emptyIcon: Icons.rate_review_outlined,
                  itemBuilder: (_, comment) =>
                      CommentCard(comment, key: ValueKey(comment.id)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Candidates extends StatefulWidget {
  const _Candidates({required this.review, required this.phase});

  final AnnualReview review;
  final ReviewPhase phase;

  @override
  State<_Candidates> createState() => _CandidatesState();
}

class _CandidatesState extends State<_Candidates> {
  ReviewOrder? _order;
  bool _isReadOnly = false;
  bool _isUnvotedOnly = false;
  String? _topicId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isSignedIn = context.watchAccountId() != null;
    final order = switch (_order) {
      final chosen? when isSignedIn || !chosen.isPersonal => chosen,
      _ => ReviewOrder.defaultFor(widget.phase, isSignedIn: isSignedIn),
    };
    return ResourceView<List<ReviewCandidate>>(
      builder: (context, candidates) {
        final topics = {
          for (final candidate in candidates)
            for (final tag in candidate.post.tags)
              if (tag.isCore) tag.id: tag,
        }.values.toList()..sort((a, b) => a.name.compareTo(b.name));
        // Judged by the votes as they were loaded: a post should not run away
        // from the finger that just voted on it.
        final shown = order.sort([
          for (final candidate in candidates)
            if ((!_isReadOnly || candidate.post.isRead) &&
                (!_isUnvotedOnly || candidate.myVote == null) &&
                (_topicId == null ||
                    candidate.post.tags.any((tag) => tag.id == _topicId)))
              candidate,
        ]);
        return [
          SliverReadableWidth(
            sliver: SliverToBoxAdapter(
              child: _PhaseCard(widget.review, widget.phase, candidates),
            ),
          ),
          SliverToBoxAdapter(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Row(
                spacing: AppSpacing.sm,
                children: [
                  if (isSignedIn) ...[
                    FilterChip(
                      label: Text(l10n.reviewFilterUnvoted),
                      selected: _isUnvotedOnly,
                      onSelected: (isOn) =>
                          setState(() => _isUnvotedOnly = isOn),
                    ),
                    FilterChip(
                      label: Text(l10n.reviewFilterRead),
                      selected: _isReadOnly,
                      onSelected: (isOn) => setState(() => _isReadOnly = isOn),
                    ),
                  ],
                  for (final topic in topics)
                    FilterChip(
                      label: Text(topic.name),
                      selected: topic.id == _topicId,
                      onSelected: (isOn) =>
                          setState(() => _topicId = isOn ? topic.id : null),
                    ),
                ],
              ),
            ),
          ),
          SliverReadableWidth(
            sliver: SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(left: AppSpacing.lg),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l10n.postCount(shown.length),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    SortMenu(
                      options: [
                        for (final order in ReviewOrder.values)
                          if (isSignedIn || !order.isPersonal) order,
                      ],
                      selected: order,
                      label: (order) => switch (order) {
                        ReviewOrder.needsVote => l10n.reviewSortNeedsVote,
                        ReviewOrder.needsReview => l10n.reviewSortNeedsReview,
                        ReviewOrder.score => l10n.reviewSortScore,
                        ReviewOrder.yourVote => l10n.reviewSortYourVote,
                        ReviewOrder.reviews => l10n.reviewSortReviews,
                      },
                      onSelected: (order) => setState(() => _order = order),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (shown.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: AppEmptyView(
                icon: Icons.filter_alt_off_outlined,
                title: l10n.reviewNoMatches,
              ),
            )
          else
            SliverReadableWidth(
              sliver: SliverList.separated(
                itemCount: shown.length,
                separatorBuilder: (_, _) => const Divider(),
                itemBuilder: (_, index) => _CandidateTile(
                  shown[index],
                  review: widget.review,
                  key: ValueKey(shown[index].post.id),
                ),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: AppSpacing.xxl)),
        ];
      },
    );
  }
}

/// Where the review is up to, and what the user has left to spend.
class _PhaseCard extends StatelessWidget {
  const _PhaseCard(this.review, this.phase, this.candidates);

  final AnnualReview review;
  final ReviewPhase phase;
  final List<ReviewCandidate> candidates;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final year = '${review.year}';
    // The last day on which it can still be done, wherever the reader is.
    final lastDay = review
        .endOf(phase)
        ?.toLocal()
        .subtract(const Duration(days: 1));
    final canSpend =
        context.watchAccountId() != null &&
        review.acceptsVotesAt(DateTime.now());
    final spent = context.select<InteractionsCubit, int>(
      (cubit) => candidates.fold(
        0,
        (sum, candidate) =>
            sum +
            (cubit.state
                    .reviewVoteOf(candidate.post.id, candidate.myVote)
                    ?.cost ??
                0),
      ),
    );
    final isOverspent = spent > AnnualReview.budget;
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(switch (phase) {
            ReviewPhase.nominations => l10n.reviewPhaseNominations,
            ReviewPhase.reviews => l10n.reviewPhaseReviews,
            ReviewPhase.voting => l10n.reviewPhaseVoting,
            ReviewPhase.results => l10n.reviewPhaseResults,
            ReviewPhase.complete => l10n.reviewPhaseComplete,
          }, style: theme.textTheme.headlineSmall),
          if (lastDay != null)
            Text(
              l10n.reviewUntil(
                intl.DateFormat.MMMMd(l10n.localeName).format(lastDay),
              ),
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          const SizedBox(height: AppSpacing.sm),
          Text(switch (phase) {
            ReviewPhase.nominations => l10n.reviewNominationsAbout(year),
            ReviewPhase.reviews => l10n.reviewReviewsAbout,
            ReviewPhase.voting => l10n.reviewVotingAbout(year),
            ReviewPhase.results => l10n.reviewResultsAbout,
            ReviewPhase.complete => l10n.reviewCompleteAbout(year),
          }, style: theme.textTheme.bodyMedium),
          if (canSpend) ...[
            const SizedBox(height: AppSpacing.lg),
            ExcludeSemantics(
              child: LinearProgressIndicator(
                value: (spent / AnnualReview.budget).clamp(0, 1),
                color: isOverspent ? theme.colorScheme.error : null,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              isOverspent
                  ? l10n.reviewOverspent('${AnnualReview.budget}')
                  : l10n.reviewSpent('$spent', '${AnnualReview.budget}'),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _CandidateTile extends StatelessWidget {
  const _CandidateTile(this.candidate, {required this.review, super.key});

  final ReviewCandidate candidate;
  final AnnualReview review;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final now = DateTime.now();
    final post = candidate.post;
    final isRead = context.select<InteractionsCubit, bool>(
      (cubit) => cubit.state.isRead(post.id, original: post.isRead),
    );
    final account = context.account;
    final canVote =
        account != null &&
        review.canVoteOn(
          post,
          userId: account.id,
          joined: account.joinedAt,
          now: now,
        );
    final score = review.phaseAt(now) == ReviewPhase.complete
        ? candidate.finalScore
        : candidate.score;
    return InkWell(
      onTap: () => context.push(post.location, extra: post),
      onLongPress: () {
        HapticFeedback.selectionClick().ignore();
        unawaited(showPostActions(context, post));
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.md,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PostTitle(post, isRead: isRead),
            const SizedBox(height: AppSpacing.xs),
            PostMeta(post),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${l10n.reviewCount(candidate.reviewCount)}  ·  '
                    '${l10n.reviewScore('${score.round()}')}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                if (review.acceptsVotesAt(now))
                  IconButton(
                    tooltip: l10n.reviewWrite,
                    icon: const Icon(Icons.rate_review_outlined, size: 20),
                    onPressed: () => _write(context),
                  )
                else
                  const SizedBox(height: AppSpacing.minTouchTarget),
              ],
            ),
            if (canVote)
              ReviewVoteBar(
                postId: post.id,
                year: review.year,
                original: candidate.myVote,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _write(BuildContext context) async {
    final written = await showCommentComposer(
      context,
      ComposeReview(candidate.post, year: review.year),
    );
    if (written != null && context.mounted) {
      unawaited(context.push(written.location));
    }
  }
}
