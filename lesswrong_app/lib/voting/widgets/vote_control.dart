import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/votes_repository.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:material_ui/material_ui.dart';

/// The two questions LessWrong asks separately: was this worth reading, and do
/// you think it is right.
enum VoteAxis { karma, agreement }

/// Up and down buttons around a score. A tap votes, a long press votes
/// strongly, and either again takes the vote back.
class VoteControl extends StatelessWidget {
  const VoteControl({
    required this.kind,
    required this.id,
    required this.votes,
    this.axis = VoteAxis.karma,
    this.size = 40,
    super.key,
  });

  final DocumentKind kind;
  final String id;

  /// The votes the document was loaded with.
  final Votes votes;
  final VoteAxis axis;

  /// Side of each button's touch target.
  final double size;

  @override
  Widget build(BuildContext context) {
    final votes = context.select<InteractionsCubit, Votes>(
      (cubit) => cubit.state.votesOf(id, this.votes),
    );
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final (mine, score, count) = switch (axis) {
      VoteAxis.karma => (votes.mine, votes.score, votes.voteCount),
      VoteAxis.agreement => (
        votes.myAgreement,
        votes.agreement,
        votes.agreementCount,
      ),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _VoteButton(
          icon: _icon(isUp: false, isStrong: mine == VoteStrength.bigDownvote),
          label: switch ((axis, mine)) {
            (VoteAxis.karma, VoteStrength.bigDownvote) => l10n.voteDownStrong,
            (VoteAxis.karma, _) => l10n.voteDown,
            (_, VoteStrength.bigDownvote) => l10n.voteDisagreeStrong,
            _ => l10n.voteDisagree,
          },
          isActive: mine.isDown,
          color: theme.colorScheme.error,
          size: size,
          onVote: ({required isStrong}) =>
              _vote(context, votes, isUp: false, isStrong: isStrong),
        ),
        Tooltip(
          message: axis == VoteAxis.karma
              ? l10n.voteKarmaTooltip(count, '$score')
              : l10n.voteAgreementTooltip(count, '$score'),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 20),
            child: Text(
              axis == VoteAxis.agreement && count == 0 ? '·' : '$score',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(
                fontSize: size < 40 ? null : 14,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: mine.isUp
                    ? theme.colorScheme.primary
                    : mine.isDown
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        _VoteButton(
          icon: _icon(isUp: true, isStrong: mine == VoteStrength.bigUpvote),
          label: switch ((axis, mine)) {
            (VoteAxis.karma, VoteStrength.bigUpvote) => l10n.voteUpStrong,
            (VoteAxis.karma, _) => l10n.voteUp,
            (_, VoteStrength.bigUpvote) => l10n.voteAgreeStrong,
            _ => l10n.voteAgree,
          },
          isActive: mine.isUp,
          color: theme.colorScheme.primary,
          size: size,
          onVote: ({required isStrong}) =>
              _vote(context, votes, isUp: true, isStrong: isStrong),
        ),
      ],
    );
  }

  IconData _icon({required bool isUp, required bool isStrong}) => switch ((
    axis,
    isUp,
    isStrong,
  )) {
    (VoteAxis.karma, true, false) => Icons.keyboard_arrow_up_rounded,
    (VoteAxis.karma, true, true) => Icons.keyboard_double_arrow_up_rounded,
    (VoteAxis.karma, false, false) => Icons.keyboard_arrow_down_rounded,
    (VoteAxis.karma, false, true) => Icons.keyboard_double_arrow_down_rounded,
    (VoteAxis.agreement, true, false) => Icons.check_rounded,
    (VoteAxis.agreement, true, true) => Icons.done_all_rounded,
    (VoteAxis.agreement, false, false) => Icons.close_rounded,
    (VoteAxis.agreement, false, true) => Icons.cancel_outlined,
  };

  void _vote(
    BuildContext context,
    Votes votes, {
    required bool isUp,
    required bool isStrong,
  }) {
    final user = context.requireAccount();
    if (user == null) return;
    final current = axis == VoteAxis.karma ? votes.mine : votes.myAgreement;
    final chosen = switch ((isUp, isStrong)) {
      (true, false) => VoteStrength.smallUpvote,
      (true, true) => VoteStrength.bigUpvote,
      (false, false) => VoteStrength.smallDownvote,
      (false, true) => VoteStrength.bigDownvote,
    };
    // A plain tap also takes back a strong vote: undoing should not need a
    // long press.
    final isUndo =
        current == chosen ||
        (!isStrong && (isUp ? current.isUp : current.isDown));
    final vote = isUndo ? VoteStrength.neutral : chosen;
    if (isStrong) {
      HapticFeedback.mediumImpact().ignore();
    } else {
      HapticFeedback.selectionClick().ignore();
    }
    context.read<InteractionsCubit>().setVotes(
      kind,
      id,
      original: this.votes,
      updated: axis == VoteAxis.karma
          ? votes.withVote(vote, user.brief)
          : votes.withAgreement(vote, user.brief),
      user: user.brief,
    );
  }
}

class _VoteButton extends StatelessWidget {
  const _VoteButton({
    required this.icon,
    required this.label,
    required this.isActive,
    required this.color,
    required this.size,
    required this.onVote,
  });

  final IconData icon;
  final String label;
  final bool isActive;
  final Color color;
  final double size;
  final void Function({required bool isStrong}) onVote;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: isActive,
    label: label,
    onLongPressHint: context.l10n.voteStrongHint,
    child: InkResponse(
      radius: size / 2,
      onTap: () => onVote(isStrong: false),
      onLongPress: () => onVote(isStrong: true),
      child: SizedBox.square(
        dimension: size,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 150),
          transitionBuilder: (child, animation) =>
              ScaleTransition(scale: animation, child: child),
          child: Icon(
            icon,
            key: ValueKey((icon, isActive)),
            size: size * (icon == Icons.check_rounded ? 0.5 : 0.56),
            color: isActive ? color : Theme.of(context).colorScheme.outline,
          ),
        ),
      ),
    ),
  );
}
