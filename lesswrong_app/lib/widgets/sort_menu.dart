import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Shows the current order of a list, and opens a menu to change it.
class SortMenu<T> extends StatelessWidget {
  const SortMenu({
    required this.options,
    required this.selected,
    required this.label,
    required this.onSelected,
    super.key,
  });

  final List<T> options;
  final T selected;
  final String Function(T option) label;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => PopupMenuButton<T>(
    tooltip: context.l10n.sort,
    initialValue: selected,
    onSelected: onSelected,
    itemBuilder: (_) => [
      for (final option in options)
        PopupMenuItem(value: option, child: Text(label(option))),
    ],
    child: SizedBox(
      height: AppSpacing.minTouchTarget,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: AppSpacing.sm),
          const Icon(Icons.sort_rounded, size: 18),
          const SizedBox(width: AppSpacing.xs),
          Text(
            label(selected),
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
    ),
  );
}
