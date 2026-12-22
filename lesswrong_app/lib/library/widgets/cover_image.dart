import 'package:cached_network_image/cached_network_image.dart';
import 'package:lesswrong_app/content/image_cache.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Artwork stored with the site's image host, at the size it is shown.
class CoverImage extends StatelessWidget {
  const CoverImage(this.imageId, {super.key});

  final String? imageId;

  /// The host prepares each width once, so keep to a few.
  static const _widths = [320, 640, 1080, 1440];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final placeholder = ColoredBox(color: colors.surfaceContainerHigh);
    final imageId = this.imageId;
    if (imageId == null || imageId.isEmpty) return placeholder;
    return LayoutBuilder(
      builder: (context, constraints) {
        final pixels =
            constraints.maxWidth * MediaQuery.devicePixelRatioOf(context);
        final width = _widths.firstWhere(
          (width) => width >= pixels,
          orElse: () => _widths.last,
        );
        return CachedNetworkImage(
          imageUrl: cloudinaryUrl(imageId, width: width),
          cacheManager: ContentImageCache(),
          fit: BoxFit.cover,
          width: double.infinity,
          height: double.infinity,
          fadeInDuration: const Duration(milliseconds: 150),
          placeholder: (_, _) => placeholder,
          errorWidget: (_, _, _) => placeholder,
        );
      },
    );
  }
}

/// A tall card with artwork, a title, and optionally how much was read.
class CoverCard extends StatelessWidget {
  const CoverCard({
    required this.title,
    required this.onTap,
    this.imageId,
    this.subtitle = '',
    this.progress,
    this.width = 156,
    super.key,
  });

  /// Height of a row of these, allowing for larger text.
  static double rowHeight(BuildContext context) =>
      104 + MediaQuery.textScalerOf(context).scale(84);

  final String title;
  final String subtitle;
  final String? imageId;
  final double? progress;
  final double width;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = this.progress ?? 0;
    return SizedBox(
      width: width,
      child: Card(
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: 92, child: CoverImage(imageId)),
              if (progress > 0)
                LinearProgressIndicator(
                  value: progress,
                  minHeight: 3,
                  backgroundColor: theme.colorScheme.outlineVariant,
                )
              else
                const SizedBox(height: 3),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.sm,
                  AppSpacing.md,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontSize: 16,
                        height: 1.2,
                      ),
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cards side by side, as wide as the screen allows.
class CardRow extends StatelessWidget {
  const CardRow({
    required this.itemCount,
    required this.itemBuilder,
    this.height,
    super.key,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final double? height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height ?? CoverCard.rowHeight(context),
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      itemCount: itemCount,
      separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.md),
      itemBuilder: itemBuilder,
    ),
  );
}
