import 'dart:math' as math;

import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// A row of chips of which one is chosen, scrolling sideways if need be.
class ChoiceBar<T> extends StatelessWidget {
  const ChoiceBar({
    required this.options,
    required this.selected,
    required this.label,
    required this.onSelected,
    this.padding = const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
    this.showCheckmark,
    super.key,
  });

  final Iterable<T> options;
  final T? selected;
  final Widget Function(T option) label;

  /// Also called with the option that is already chosen.
  final ValueChanged<T> onSelected;
  final EdgeInsets padding;
  final bool? showCheckmark;

  /// The height of the bar, for where it has to be known in advance.
  static double heightOf(BuildContext context) => math.max(
    AppSpacing.minTouchTarget,
    MediaQuery.textScalerOf(context).scale(20) + 20,
  );

  @override
  Widget build(BuildContext context) => SizedBox(
    height: heightOf(context),
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: padding,
      children: [
        for (final (index, option) in options.indexed)
          Padding(
            padding: EdgeInsets.only(left: index == 0 ? 0 : AppSpacing.sm),
            child: ChoiceChip(
              showCheckmark: showCheckmark,
              selected: option == selected,
              label: label(option),
              onSelected: (_) => onSelected(option),
            ),
          ),
      ],
    ),
  );
}
