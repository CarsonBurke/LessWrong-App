import 'package:material_ui/material_ui.dart';

/// An app bar title that appears once the page's own heading has scrolled out
/// of sight, so that the name is never on screen twice.
class ScrolledTitle extends StatefulWidget {
  const ScrolledTitle(this.title, {this.threshold = 64, super.key});

  final String title;

  /// How far the page scrolls before its heading is gone.
  final double threshold;

  @override
  State<ScrolledTitle> createState() => _ScrolledTitleState();
}

class _ScrolledTitleState extends State<ScrolledTitle> {
  ScrollNotificationObserverState? _observer;
  bool _isVisible = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _observer?.removeListener(_onScroll);
    _observer = ScrollNotificationObserver.maybeOf(context)
      ?..addListener(_onScroll);
  }

  @override
  void dispose() {
    _observer?.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical || notification.depth != 0) {
      return;
    }
    final isVisible = notification.metrics.pixels > widget.threshold;
    if (isVisible != _isVisible) setState(() => _isVisible = isVisible);
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    excluding: !_isVisible,
    child: AnimatedOpacity(
      opacity: _isVisible ? 1 : 0,
      duration: const Duration(milliseconds: 180),
      child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
  );
}
