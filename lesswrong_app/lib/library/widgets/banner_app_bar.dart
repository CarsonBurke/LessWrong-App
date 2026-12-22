import 'package:lesswrong_app/library/widgets/cover_image.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// An app bar with a picture behind it that folds away on scrolling. Without
/// a picture it is an ordinary one.
class BannerAppBar extends StatelessWidget {
  const BannerAppBar({
    required this.title,
    required this.imageId,
    this.actions,
    super.key,
  });

  final String title;
  final String? imageId;
  final List<Widget>? actions;

  static const _height = 190.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (imageId == null) {
      return SliverAppBar(
        pinned: true,
        title: ScrolledTitle(title),
        actions: actions,
      );
    }
    // On the picture, controls need their own background to stay visible.
    final buttons = IconButtonThemeData(
      style: IconButton.styleFrom(
        backgroundColor: colors.surface.withValues(alpha: 0.75),
        foregroundColor: colors.onSurface,
      ),
    );
    return IconButtonTheme(
      data: buttons,
      child: SliverLayoutBuilder(
        builder: (context, constraints) {
          final isFolded = constraints.scrollOffset > _height - kToolbarHeight;
          return SliverAppBar(
            pinned: true,
            expandedHeight: _height,
            actions: [
              ...?actions,
              const SizedBox(width: AppSpacing.xs),
            ],
            title: AnimatedOpacity(
              opacity: isFolded ? 1 : 0,
              duration: const Duration(milliseconds: 150),
              child: Text(title),
            ),
            flexibleSpace: FlexibleSpaceBar(
              background: Stack(
                fit: StackFit.expand,
                children: [
                  CoverImage(imageId),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          // For the clock to stand out from any picture.
                          colors.surface.withValues(alpha: 0.8),
                          colors.surface.withValues(alpha: 0.6),
                          colors.surface.withValues(alpha: 0),
                          colors.surface,
                        ],
                        stops: const [0, 0.2, 0.45, 1],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
