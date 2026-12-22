import 'dart:math' as math;

import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Caps [child] at a comfortable measure for long-form reading and centres it.
///
/// Without this, body text stretches edge to edge on tablets and desktop,
/// where over-long lines become hard to track.
class ReadableWidth extends StatelessWidget {
  const ReadableWidth({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: AppSpacing.readableWidth,
        ),
        child: child,
      ),
    );
  }
}

/// [ReadableWidth] for slivers.
class SliverReadableWidth extends StatelessWidget {
  const SliverReadableWidth({required this.sliver, super.key});

  final Widget sliver;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) => SliverPadding(
      padding: EdgeInsets.symmetric(
        horizontal: math.max(
          0,
          (constraints.crossAxisExtent - AppSpacing.readableWidth) / 2,
        ),
      ),
      sliver: sliver,
    ),
  );
}
