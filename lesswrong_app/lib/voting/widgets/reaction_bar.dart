import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/votes_repository.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:lesswrong_app/voting/reaction_types.dart';
import 'package:lesswrong_app/voting/widgets/reaction_icon.dart';
import 'package:lesswrong_app/voting/widgets/reaction_sheets.dart';
import 'package:material_ui/material_ui.dart';

/// The reactions a document has received, and a way to add one.
class ReactionBar extends StatelessWidget {
  const ReactionBar({
    required this.kind,
    required this.id,
    required this.votes,
    this.canAdd = true,
    super.key,
  });

  final DocumentKind kind;
  final String id;
  final Votes votes;
  final bool canAdd;

  @override
  Widget build(BuildContext context) {
    final votes = context.select<InteractionsCubit, Votes>(
      (cubit) => cubit.state.votesOf(id, this.votes),
    );
    final tally = votes.tally(context.watchAccountId());
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final entry in tally)
          _ReactionChip(
            entry: entry,
            onTap: () => showReactionDetails(
              context,
              kind: kind,
              id: id,
              votes: this.votes,
              name: entry.name,
            ),
            onLongPress: () => toggleReaction(
              context,
              kind: kind,
              id: id,
              original: this.votes,
              name: entry.name,
            ),
          ),
        if (canAdd && votes.hasReactions)
          ReactButton(kind: kind, id: id, votes: this.votes),
      ],
    );
  }
}

/// Opens the reactions to choose from.
class ReactButton extends StatelessWidget {
  const ReactButton({
    required this.kind,
    required this.id,
    required this.votes,
    super.key,
  });

  final DocumentKind kind;
  final String id;
  final Votes votes;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.l10n.reactionAdd,
    icon: const Icon(Icons.add_reaction_outlined, size: 19),
    color: Theme.of(context).colorScheme.outline,
    onPressed: () =>
        showReactionPicker(context, kind: kind, id: id, votes: votes),
  );
}

class _ReactionChip extends StatelessWidget {
  const _ReactionChip({
    required this.entry,
    required this.onTap,
    required this.onLongPress,
  });

  final ReactionTally entry;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final type = ReactionType.of(entry.name);
    return Semantics(
      button: true,
      selected: entry.mine,
      label: '${type.label}, ${entry.count}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: Center(
            widthFactor: 1,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.sm,
                vertical: 3,
              ),
              decoration: BoxDecoration(
                color: entry.mine
                    ? theme.colorScheme.primaryContainer
                    : theme.colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ReactionIcon(type, size: 15),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    '${entry.count}',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Adds or withdraws the signed-in user's reaction.
void toggleReaction(
  BuildContext context, {
  required DocumentKind kind,
  required String id,
  required Votes original,
  required String name,
  ReactionStance? stance,
  String? quote,
}) {
  final user = context.requireAccount();
  if (user == null) return;
  final cubit = context.read<InteractionsCubit>();
  final current = cubit.state.votesOf(id, original);
  // Joining in on somebody else's reaction seconds it.
  final exists = current.reactions.any(
    (reaction) =>
        reaction.name == name &&
        reaction.quote == quote &&
        reaction.userId != user.id,
  );
  HapticFeedback.selectionClick().ignore();
  cubit.setVotes(
    kind,
    id,
    original: original,
    updated: current.withReaction(
      name,
      user.brief,
      stance:
          stance ?? (exists ? ReactionStance.seconded : ReactionStance.created),
      quote: quote,
    ),
    user: user.brief,
  );
}
