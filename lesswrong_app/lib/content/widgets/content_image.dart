import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lesswrong_app/content/image_cache.dart';
import 'package:lesswrong_app/content/image_urls.dart';
import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/content/widgets/cached_svg.dart';
import 'package:lesswrong_app/content/widgets/content_scope.dart';
import 'package:lesswrong_app/content/widgets/flow_text.dart';
import 'package:lesswrong_app/content/widgets/image_viewer.dart';
import 'package:lesswrong_app/content/widgets/intrinsic_width_hint.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// A figure: the image, its caption, and a tap to see it full screen.
class ContentImage extends StatelessWidget {
  const ContentImage(this.image, {super.key});

  final ImageBlock image;

  @override
  Widget build(BuildContext context) {
    final scope = ContentScope.of(context);
    final caption = image.caption;
    return Column(
      children: [
        GestureDetector(
          onTap: () => _open(context, scope),
          child: Hero(
            tag: image,
            child: FractionallySizedBox(
              widthFactor: image.shownWidthFactor,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppSpacing.xs),
                child: ContentNetworkImage(
                  url: image.url,
                  aspectRatio: image.aspectRatio,
                  semanticLabel: image.alt,
                  isForWhitePage: true,
                ),
              ),
            ),
          ),
        ),
        if (caption != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: FlowText(
              caption,
              style: scope.theme.small.muted().body,
              align: ContentAlign.center,
            ),
          ),
      ],
    );
  }

  void _open(BuildContext context, ContentScope scope) {
    final href = image.href;
    // A linked thumbnail goes where the author pointed it, unless that is just
    // a larger copy of the picture.
    if (href != null && !_imageFile.hasMatch(href)) {
      openContentLink(scope, href);
      return;
    }
    final images = scope.document.blocks.expand(imagesIn).toList();
    unawaited(
      showImageViewer(
        context,
        images: images.contains(image) ? images : [image],
        initial: image,
      ),
    );
  }

  static final _imageFile = RegExp(
    r'cloudinary\.com|\.(png|jpe?g|gif|webp|svg)(\?|$)',
    caseSensitive: false,
  );
}

/// Loads an image at the size it is shown, holding its place while it does.
class ContentNetworkImage extends StatelessWidget {
  const ContentNetworkImage({
    required this.url,
    this.aspectRatio,
    this.semanticLabel = '',
    this.fit = BoxFit.contain,
    this.isForWhitePage = false,
    super.key,
  });

  final String url;
  final double? aspectRatio;
  final String semanticLabel;
  final BoxFit fit;

  /// Whether transparent parts are likely to need white behind them, as in
  /// diagrams with black lines.
  final bool isForWhitePage;

  static bool isSvg(String url) =>
      Uri.tryParse(url)?.path.toLowerCase().endsWith('.svg') ?? false;

  /// Shapes learned from images already shown, so that scrolling back does not
  /// make the page jump.
  static final Map<String, double> _knownRatios = {};

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (isSvg(url)) {
      return ColoredBox(
        // Most diagrams assume a white page.
        color: Colors.white,
        child: SvgPicture(
          CachedSvgLoader(url),
          semanticsLabel: semanticLabel,
          placeholderBuilder: (_) => const AspectRatio(aspectRatio: 1.6),
          errorBuilder: (_, _, _) => const _Placeholder(ratio: 2.4),
        ),
      );
    }

    final ratio = aspectRatio ?? _knownRatios[url];
    return IntrinsicWidthHint(
      width: 200,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 320.0;
          final pixels = (width * MediaQuery.devicePixelRatioOf(context))
              .ceil();
          final image = CachedNetworkImage(
            imageUrl: sizedImageUrl(url, pixels),
            cacheManager: ContentImageCache(),
            memCacheWidth: pixels,
            fit: fit,
            fadeInDuration: const Duration(milliseconds: 180),
            fadeOutDuration: const Duration(milliseconds: 80),
            imageBuilder: (context, provider) {
              _rememberRatio(provider);
              return Image(
                image: provider,
                fit: fit,
                color:
                    isForWhitePage &&
                        Theme.of(context).brightness == Brightness.dark
                    ? Colors.white
                    : null,
                colorBlendMode: BlendMode.dstOver,
                semanticLabel: semanticLabel.isEmpty ? null : semanticLabel,
                excludeFromSemantics: semanticLabel.isEmpty,
              );
            },
            placeholder: (_, _) => _Placeholder(ratio: ratio ?? 1.6),
            errorWidget: (_, _, _) => _Placeholder(
              ratio: ratio ?? 2.4,
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.md),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.broken_image_outlined, color: colors.outline),
                    if (semanticLabel.isNotEmpty)
                      Flexible(
                        child: Text(
                          semanticLabel,
                          textAlign: TextAlign.center,
                          overflow: TextOverflow.fade,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
          return ratio == null || fit != BoxFit.contain
              ? image
              : AspectRatio(aspectRatio: ratio, child: image);
        },
      ),
    );
  }

  void _rememberRatio(ImageProvider provider) {
    if (_knownRatios.containsKey(url)) return;
    final stream = provider.resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        _knownRatios[url] = info.image.width / info.image.height;
        info.dispose();
        stream.removeListener(listener);
      },
      onError: (_, _) => stream.removeListener(listener),
    );
    stream.addListener(listener);
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.ratio, this.child});

  final double ratio;
  final Widget? child;

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: ratio,
    child: ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      child: child,
    ),
  );
}
