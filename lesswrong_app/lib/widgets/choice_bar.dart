import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// A row of chips of which one is chosen, scrolling sideways if need be to
/// keep that one in view.
class ChoiceBar<T> extends StatefulWidget {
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
    MediaQuery.textScalerOf(
          context,
        ).heightOf(Theme.of(context).textTheme.labelMedium!) +
        AppSpacing.lg,
  );

  @override
  State<ChoiceBar<T>> createState() => _ChoiceBarState<T>();
}

class _ChoiceBarState<T> extends State<ChoiceBar<T>> {
  /// One for each option, rather than one for whichever is chosen: that would
  /// replace the chip just tapped, and screen readers would lose their place.
  final Map<T, GlobalKey> _chips = {};

  @override
  void initState() {
    super.initState();
    _show(Duration.zero);
  }

  @override
  void didUpdateWidget(ChoiceBar<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) {
      _show(const Duration(milliseconds: 200));
    }
  }

  /// Brings the chosen chip to the middle, as far as the ends of the bar
  /// allow, so that one sees there is more on either side.
  void _show(Duration duration) =>
      SchedulerBinding.instance.addPostFrameCallback((_) {
        final chip = _chips[widget.selected]?.currentContext;
        if (chip == null) return;
        // Only this bar: the page it is on should stay where it is.
        Scrollable.of(chip).position.ensureVisible(
          chip.findRenderObject()!,
          alignment: 0.5,
          duration: duration,
          curve: Curves.easeOutCubic,
        );
      });

  @override
  Widget build(BuildContext context) => SizedBox(
    height: ChoiceBar.heightOf(context),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: widget.padding,
      child: Row(
        children: [
          for (final (index, option) in widget.options.indexed)
            Padding(
              key: _chips.putIfAbsent(option, GlobalKey.new),
              padding: EdgeInsets.only(left: index == 0 ? 0 : AppSpacing.sm),
              child: ChoiceChip(
                showCheckmark: widget.showCheckmark,
                selected: option == widget.selected,
                label: widget.label(option),
                onSelected: (_) => widget.onSelected(option),
              ),
            ),
        ],
      ),
    ),
  );
}
