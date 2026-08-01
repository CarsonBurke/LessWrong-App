import 'package:flutter/material.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';

/// The karma score of a post, shown as a compact leading badge.
class KarmaBadge extends StatelessWidget {
  const KarmaBadge({required this.score, super.key});

  /// Score above which a post is treated as notable and tinted accordingly.
  static const highlightThreshold = 100;

  final int score;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isHighlighted = score >= highlightThreshold;

    return Semantics(
      label: context.l10n.postKarma(score),
      excludeSemantics: true,
      child: Container(
        width: 44,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        decoration: BoxDecoration(
          color: isHighlighted
              ? theme.colorScheme.primary.withValues(alpha: 0.12)
              : theme.colorScheme.surfaceContainerHigh,
          borderRadius: const BorderRadius.all(Radius.circular(AppSpacing.sm)),
        ),
        child: Text(
          '$score',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleSmall?.copyWith(
            color: isHighlighted
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurface,
          ),
        ),
      ),
    );
  }
}
