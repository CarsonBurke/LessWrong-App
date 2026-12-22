import 'dart:async';

import 'package:material_ui/material_ui.dart';

/// Announces that the tab already showing was tapped again.
class TabReselection extends InheritedWidget {
  const TabReselection({
    required this.taps,
    required super.child,
    super.key,
  });

  /// Emits the index of the tab.
  final Stream<int> taps;

  static Stream<int>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TabReselection>()?.taps;

  @override
  bool updateShouldNotify(TabReselection oldWidget) => taps != oldWidget.taps;
}

/// Scrolls [controller] to the top when its tab is tapped again, and when
/// already there calls [onAlreadyAtTop], usually to refresh.
class ScrollsToTopOnReselect extends StatefulWidget {
  const ScrollsToTopOnReselect({
    required this.controller,
    required this.child,
    this.onAlreadyAtTop,
    this.isActive = true,
    super.key,
  });

  final ScrollController controller;
  final VoidCallback? onAlreadyAtTop;
  final bool isActive;
  final Widget child;

  @override
  State<ScrollsToTopOnReselect> createState() => _ScrollsToTopOnReselectState();
}

class _ScrollsToTopOnReselectState extends State<ScrollsToTopOnReselect> {
  StreamSubscription<int>? _subscription;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    unawaited(_subscription?.cancel());
    _subscription = TabReselection.maybeOf(context)?.listen((_) => _onTap());
  }

  void _onTap() {
    // Every tab hears about it; only the visible one is ticking.
    if (!widget.isActive ||
        !TickerMode.valuesOf(context).enabled ||
        !widget.controller.hasClients) {
      return;
    }
    if (widget.controller.offset <= 0) {
      widget.onAlreadyAtTop?.call();
      return;
    }
    widget.controller.animateTo(
      0,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
