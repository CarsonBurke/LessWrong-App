import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Placeholder rows in the shape of a list that is still loading.
class SkeletonList extends StatefulWidget {
  const SkeletonList({this.itemCount = 8, super.key});

  final int itemCount;

  @override
  State<SkeletonList> createState() => _SkeletonListState();
}

class _SkeletonListState extends State<SkeletonList>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    lowerBound: 0.45,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 0.8;
    } else {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: FadeTransition(
        opacity: _controller,
        child: Column(
          children: [
            for (var index = 0; index < widget.itemCount; index++)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.lg,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Uneven, like real titles.
                    SkeletonBar(widthFactor: [0.92, 0.7, 0.84][index % 3]),
                    const SizedBox(height: AppSpacing.sm),
                    SkeletonBar(
                      widthFactor: [0.4, 0.52, 0.34][index % 3],
                      height: 10,
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class SkeletonBar extends StatelessWidget {
  const SkeletonBar({this.widthFactor = 1, this.height = 16, super.key});

  final double widthFactor;
  final double height;

  @override
  Widget build(BuildContext context) => FractionallySizedBox(
    widthFactor: widthFactor,
    child: Container(
      height: height,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(AppSpacing.xs),
      ),
    ),
  );
}
