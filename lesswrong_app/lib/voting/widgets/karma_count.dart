import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// A score at a glance, marked with the arrow that votes are cast with.
class KarmaCount extends StatelessWidget {
  const KarmaCount(this.votes, {this.isProminent = false, super.key});

  final Votes votes;

  /// Whether it is what a reader looks for first.
  final bool isProminent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mine = votes.mine;
    final voted = mine.isUp
        ? colors.primary
        : mine.isDown
        ? colors.error
        : null;
    return Semantics(
      label: context.l10n.postKarma(votes.score),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            mine.isDown || (!mine.isUp && votes.score < 0)
                ? Icons.arrow_downward_rounded
                : Icons.arrow_upward_rounded,
            size: 13,
            applyTextScaling: true,
            color: voted ?? colors.outline,
          ),
          const SizedBox(width: AppSpacing.xxs),
          Text(
            '${votes.score}',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: isProminent ? FontWeight.w600 : null,
              fontVariations: isProminent
                  ? const [FontVariation.weight(600)]
                  : null,
              color: voted ?? (isProminent ? colors.onSurface : null),
            ),
          ),
        ],
      ),
    );
  }
}
