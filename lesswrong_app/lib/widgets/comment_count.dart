import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// How many comments or replies there are, marked with a speech bubble.
class CommentCount extends StatelessWidget {
  const CommentCount(
    this.count, {
    required this.semanticsLabel,
    this.hasNew = false,
    super.key,
  });

  final int count;
  final String semanticsLabel;

  /// Whether some were written since the reader last looked.
  final bool hasNew;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      label: semanticsLabel,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.mode_comment_outlined,
            size: 13,
            applyTextScaling: true,
            color: hasNew ? colors.primary : colors.outline,
          ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            '$count',
            style: theme.textTheme.bodySmall?.copyWith(
              color: hasNew ? colors.primary : null,
            ),
          ),
        ],
      ),
    );
  }
}
