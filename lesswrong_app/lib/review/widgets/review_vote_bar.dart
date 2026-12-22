import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:material_ui/material_ui.dart';

/// The seven votes of the annual review side by side, with the meaning and
/// price of the chosen one below.
class ReviewVoteBar extends StatelessWidget {
  const ReviewVoteBar({
    required this.postId,
    required this.year,
    required this.original,
    super.key,
  });

  final String postId;
  final int year;

  /// The vote as it was when the post was loaded.
  final ReviewVote? original;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final selected = context.select<InteractionsCubit, ReviewVote?>(
      (cubit) => cubit.state.reviewVoteOf(postId, original),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: theme.colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(AppSpacing.radius),
          clipBehavior: Clip.antiAlias,
          child: Row(
            children: [
              for (final vote in ReviewVote.values)
                Expanded(
                  child: _Choice(
                    vote,
                    isSelected: vote == selected,
                    onTap: () => _vote(context, vote),
                  ),
                ),
            ],
          ),
        ),
        if (selected != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              '${reviewVoteLabel(l10n, selected)}  ·  '
              '${l10n.reviewVoteCost(selected.cost)}',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }

  void _vote(BuildContext context, ReviewVote vote) {
    HapticFeedback.selectionClick().ignore();
    unawaited(
      context.read<InteractionsCubit>().setReviewVote(
        postId,
        vote,
        original: original,
        year: year,
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice(this.vote, {required this.isSelected, required this.onTap});

  final ReviewVote vote;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (background, foreground) = switch (vote.points.sign) {
      _ when !isSelected => (null, colors.onSurfaceVariant),
      1 => (colors.primary, colors.onPrimary),
      -1 => (colors.error, colors.onError),
      _ => (colors.secondary, colors.onSecondary),
    };
    return Semantics(
      button: true,
      selected: isSelected,
      label: context.l10n.reviewVoteOf(reviewVoteLabel(context.l10n, vote)),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          height: AppSpacing.minTouchTarget,
          color: background,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xs),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  // A true minus sign is as wide as the plus.
                  switch (vote.points) {
                    > 0 => '+${vote.points}',
                    < 0 => '−${-vote.points}',
                    _ => '0',
                  },
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: foreground,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String reviewVoteLabel(AppLocalizations l10n, ReviewVote vote) =>
    switch (vote) {
      ReviewVote.veryHarmful => l10n.reviewVoteVeryHarmful,
      ReviewVote.harmful => l10n.reviewVoteHarmful,
      ReviewVote.bad => l10n.reviewVoteBad,
      ReviewVote.neutral => l10n.reviewVoteNeutral,
      ReviewVote.good => l10n.reviewVoteGood,
      ReviewVote.important => l10n.reviewVoteImportant,
      ReviewVote.veryImportant => l10n.reviewVoteVeryImportant,
    };
