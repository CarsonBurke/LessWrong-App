import 'package:material_ui/material_ui.dart';

/// Pull to refresh in the app's colours.
class RefreshView extends StatelessWidget {
  const RefreshView({
    required this.onRefresh,
    required this.child,
    this.edgeOffset = 0,
    super.key,
  });

  final Future<void> Function() onRefresh;
  final Widget child;
  final double edgeOffset;

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: onRefresh,
    edgeOffset: edgeOffset,
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
    child: child,
  );
}
