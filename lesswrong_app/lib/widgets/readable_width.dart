import 'package:flutter/material.dart';
import 'package:lesswrong_app/theme/theme.dart';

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
