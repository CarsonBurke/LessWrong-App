import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lesswrong_app/content/image_cache.dart';
import 'package:lesswrong_app/content/widgets/cached_svg.dart';
import 'package:lesswrong_app/voting/reaction_types.dart';
import 'package:material_ui/material_ui.dart';

/// A reaction's artwork, in the colour of the text around it.
class ReactionIcon extends StatelessWidget {
  const ReactionIcon(this.type, {this.size = 18, this.color, super.key});

  final ReactionType type;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final color = this.color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    final url = type.imageUrl.toString();
    // Offline before it was ever loaded, the first letters stand in.
    Widget fallback(BuildContext context, Object _, Object? _) => Center(
      child: Text(
        type.label.characters.take(2).toString(),
        style: TextStyle(fontSize: size * 0.6, color: color, height: 1),
      ),
    );
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: type.isVector
            ? SvgPicture(
                CachedSvgLoader(url),
                colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                errorBuilder: fallback,
              )
            : CachedNetworkImage(
                imageUrl: url,
                cacheManager: ContentImageCache(),
                color: color,
                errorWidget: fallback,
              ),
      ),
    );
  }
}
