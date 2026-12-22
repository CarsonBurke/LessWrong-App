import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Names a section of a page, with an optional way to see all of it.
class SectionHeader extends StatelessWidget {
  const SectionHeader(
    this.title, {
    this.onSeeAll,
    this.isAtTop = false,
    super.key,
  });

  final String title;
  final VoidCallback? onSeeAll;

  /// Whether nothing comes before it that needs keeping apart.
  final bool isAtTop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        isAtTop ? 0 : AppSpacing.xl,
        AppSpacing.sm,
        AppSpacing.sm,
      ),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: theme.textTheme.titleLarge),
            ),
          ),
          if (onSeeAll != null)
            TextButton(onPressed: onSeeAll, child: Text(context.l10n.seeAll))
          else
            const SizedBox(height: AppSpacing.minTouchTarget),
        ],
      ),
    );
  }
}
