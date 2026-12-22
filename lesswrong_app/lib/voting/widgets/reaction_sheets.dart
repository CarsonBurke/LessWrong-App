import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/votes_repository.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:lesswrong_app/voting/reaction_types.dart';
import 'package:lesswrong_app/voting/widgets/reaction_bar.dart';
import 'package:lesswrong_app/voting/widgets/reaction_icon.dart';
import 'package:material_ui/material_ui.dart';

/// Lets the user pick a reaction, for the whole document or for one [quote].
Future<void> showReactionPicker(
  BuildContext context, {
  required DocumentKind kind,
  required String id,
  required Votes votes,
  String? quote,
}) async {
  if (context.requireAccount() == null) return;
  final name = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (_) => _ReactionPicker(quote: quote),
  );
  if (name == null || !context.mounted) return;
  toggleReaction(
    context,
    kind: kind,
    id: id,
    original: votes,
    name: name,
    quote: quote,
  );
}

class _ReactionPicker extends StatefulWidget {
  const _ReactionPicker({this.quote});

  final String? quote;

  @override
  State<_ReactionPicker> createState() => _ReactionPickerState();
}

class _ReactionPickerState extends State<_ReactionPicker> {
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final query = _filter.trim().toLowerCase();
    final quote = widget.quote;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.62,
      maxChildSize: 0.92,
      builder: (context, controller) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: CustomScrollView(
          controller: controller,
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (quote != null) ...[
                      Text(
                        '“$quote”',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontStyle: FontStyle.italic,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    TextField(
                      decoration: InputDecoration(
                        hintText: l10n.reactionSearch,
                        prefixIcon: const Icon(Icons.search_rounded),
                        isDense: true,
                      ),
                      onChanged: (value) => setState(() => _filter = value),
                    ),
                  ],
                ),
              ),
            ),
            for (final group in ReactionGroup.values)
              if (group != ReactionGroup.retired)
                ..._group(context, group, query),
            const SliverPadding(
              padding: EdgeInsets.only(bottom: AppSpacing.xl),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _group(
    BuildContext context,
    ReactionGroup group,
    String query,
  ) {
    final types = [
      for (final type in reactionTypes)
        if (type.group == group && type.label.toLowerCase().contains(query))
          type,
    ];
    if (types.isEmpty) return const [];
    final l10n = context.l10n;
    return [
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.xs,
        ),
        sliver: SliverToBoxAdapter(
          child: Text(
            switch (group) {
              ReactionGroup.common => l10n.reactionGroupCommon,
              ReactionGroup.feelings => l10n.reactionGroupFeelings,
              ReactionGroup.reasoning => l10n.reactionGroupReasoning,
              ReactionGroup.discussion => l10n.reactionGroupDiscussion,
              ReactionGroup.likelihood => l10n.reactionGroupLikelihood,
              ReactionGroup.retired => '',
            },
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        sliver: SliverGrid.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 96,
            mainAxisExtent: 78,
          ),
          itemCount: types.length,
          itemBuilder: (context, index) => InkWell(
            borderRadius: BorderRadius.circular(AppSpacing.radius),
            onTap: () => Navigator.pop(context, types[index].name),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(1, AppSpacing.md, 1, 0),
              child: Column(
                children: [
                  ReactionIcon(
                    types[index],
                    size: 26,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    types[index].label,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style:
                        Theme.of(
                              context,
                            ).textTheme.labelSmall
                            ?.copyWith(height: 1.15, letterSpacing: 0),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ];
  }
}

/// Shows who reacted and what they were reacting to. With no [name], shows
/// everything attached to [quote].
Future<void> showReactionDetails(
  BuildContext context, {
  required DocumentKind kind,
  required String id,
  required Votes votes,
  String? name,
  String? quote,
}) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  builder: (_) => _ReactionDetails(
    kind: kind,
    id: id,
    votes: votes,
    name: name,
    quote: quote,
  ),
);

class _ReactionDetails extends StatelessWidget {
  const _ReactionDetails({
    required this.kind,
    required this.id,
    required this.votes,
    this.name,
    this.quote,
  });

  final DocumentKind kind;
  final String id;
  final Votes votes;
  final String? name;
  final String? quote;

  @override
  Widget build(BuildContext context) {
    final current = context.select<InteractionsCubit, Votes>(
      (cubit) => cubit.state.votesOf(id, votes),
    );
    final relevant = current.reactions.where(
      (reaction) =>
          (name == null || reaction.name == name) &&
          (quote == null || reaction.quote == quote),
    );
    final groups = <(String, String?), List<Reaction>>{};
    for (final reaction in relevant) {
      groups
          .putIfAbsent((reaction.name, reaction.quote), () => [])
          .add(reaction);
    }
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      child: SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          children: [
            for (final MapEntry(key: (name, quote), value: reactions)
                in groups.entries)
              _ReactionGroupRow(
                type: ReactionType.of(name),
                quote: quote,
                reactions: reactions,
                onStance: (stance) => toggleReaction(
                  context,
                  kind: kind,
                  id: id,
                  original: votes,
                  name: name,
                  stance: stance,
                  quote: quote,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ReactionGroupRow extends StatelessWidget {
  const _ReactionGroupRow({
    required this.type,
    required this.quote,
    required this.reactions,
    required this.onStance,
  });

  final ReactionType type;
  final String? quote;
  final List<Reaction> reactions;
  final ValueChanged<ReactionStance> onStance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    String names({required bool against}) => reactions
        .where(
          (reaction) =>
              (reaction.stance == ReactionStance.disagreed) == against,
        )
        .map((reaction) => reaction.displayName)
        .join(', ');
    final inFavour = names(against: false);
    final against = names(against: true);
    final userId = context.watchAccountId();
    final mine = reactions
        .where((reaction) => reaction.userId == userId)
        .firstOrNull;
    final quote = this.quote;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.md),
            child: ReactionIcon(
              type,
              size: 26,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        type.label,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    IconButton(
                      tooltip: l10n.reactionSecond,
                      isSelected:
                          mine != null &&
                          mine.stance != ReactionStance.disagreed,
                      icon: const Icon(Icons.thumb_up_outlined, size: 20),
                      selectedIcon: const Icon(Icons.thumb_up, size: 20),
                      onPressed: () => onStance(ReactionStance.seconded),
                    ),
                    IconButton(
                      tooltip: l10n.reactionOppose,
                      isSelected: mine?.stance == ReactionStance.disagreed,
                      icon: const Icon(Icons.thumb_down_outlined, size: 20),
                      selectedIcon: const Icon(Icons.thumb_down, size: 20),
                      onPressed: () => onStance(ReactionStance.disagreed),
                    ),
                  ],
                ),
                if (quote != null)
                  Text(
                    '“$quote”',
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                if (inFavour.isNotEmpty)
                  Text(inFavour, style: theme.textTheme.bodySmall),
                if (against.isNotEmpty)
                  Text(
                    l10n.reactionOpposedBy(against),
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
