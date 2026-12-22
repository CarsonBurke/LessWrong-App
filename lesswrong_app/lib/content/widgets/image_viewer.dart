import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:lesswrong_app/content/image_cache.dart';
import 'package:lesswrong_app/content/image_urls.dart';
import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/content/widgets/content_image.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

/// Opens [initial] full screen, with the document's other [images] a swipe
/// away.
Future<void> showImageViewer(
  BuildContext context, {
  required List<ImageBlock> images,
  required ImageBlock initial,
}) => Navigator.of(context, rootNavigator: true).push(
  PageRouteBuilder<void>(
    opaque: false,
    barrierColor: Colors.black,
    pageBuilder: (_, _, _) => _ImageViewer(images: images, initial: initial),
    transitionsBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  ),
);

class _ImageViewer extends StatefulWidget {
  const _ImageViewer({required this.images, required this.initial});

  final List<ImageBlock> images;
  final ImageBlock initial;

  @override
  State<_ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<_ImageViewer> {
  late int _index = widget.images.indexOf(widget.initial);
  late final PageController _pages = PageController(initialPage: _index);
  bool _isZoomed = false;
  bool _showsChrome = true;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = widget.images[_index];
    final caption = image.caption?.plainText.trim() ?? '';
    final text = caption.isEmpty ? image.alt : caption;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Theme(
        data: AppTheme.build(AppPalette.black),
        child: Scaffold(
          backgroundColor: Colors.transparent,
          extendBodyBehindAppBar: true,
          appBar: _showsChrome
              ? AppBar(
                  backgroundColor: Colors.black54,
                  foregroundColor: Colors.white,
                  leading: const CloseButton(),
                  title: widget.images.length < 2
                      ? null
                      : Text('${_index + 1} / ${widget.images.length}'),
                  actions: [
                    IconButton(
                      tooltip: context.l10n.share,
                      icon: const Icon(Icons.share_outlined),
                      onPressed: () => SharePlus.instance.share(
                        ShareParams(uri: Uri.parse(image.url)),
                      ),
                    ),
                  ],
                )
              : null,
          body: Stack(
            children: [
              PageView.builder(
                controller: _pages,
                // While zoomed in, dragging pans the image instead.
                physics: _isZoomed
                    ? const NeverScrollableScrollPhysics()
                    : null,
                itemCount: widget.images.length,
                onPageChanged: (index) => setState(() => _index = index),
                itemBuilder: (context, index) => _ZoomableImage(
                  image: widget.images[index],
                  isCurrent: index == _index,
                  onTap: () => setState(() => _showsChrome = !_showsChrome),
                  onZoomChanged: (isZoomed) =>
                      setState(() => _isZoomed = isZoomed),
                ),
              ),
              if (_showsChrome && text.isNotEmpty)
                Align(
                  alignment: Alignment.bottomCenter,
                  child: ColoredBox(
                    color: Colors.black54,
                    child: SafeArea(
                      top: false,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minWidth: double.infinity,
                          maxHeight: 160,
                        ),
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Text(
                            text,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ZoomableImage extends StatefulWidget {
  const _ZoomableImage({
    required this.image,
    required this.isCurrent,
    required this.onTap,
    required this.onZoomChanged,
  });

  final ImageBlock image;
  final bool isCurrent;
  final VoidCallback onTap;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<_ZoomableImage> createState() => _ZoomableImageState();
}

class _ZoomableImageState extends State<_ZoomableImage>
    with SingleTickerProviderStateMixin {
  static const _doubleTapScale = 2.5;

  final _transform = TransformationController();
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  )..addListener(_animate);
  Matrix4Tween? _tween;
  Offset _doubleTapPosition = Offset.zero;
  double _drag = 0;

  bool get _isZoomed => _transform.value.getMaxScaleOnAxis() > 1.01;

  void _animate() {
    final tween = _tween;
    if (tween == null) return;
    _transform.value = tween.transform(
      Curves.easeOut.transform(_animation.value),
    );
  }

  Future<void> _toggleZoom() async {
    final target = Matrix4.identity();
    if (!_isZoomed) {
      target
        ..translateByDouble(
          -_doubleTapPosition.dx * (_doubleTapScale - 1),
          -_doubleTapPosition.dy * (_doubleTapScale - 1),
          0,
          1,
        )
        ..scaleByDouble(_doubleTapScale, _doubleTapScale, 1, 1);
    }
    _tween = Matrix4Tween(begin: _transform.value.clone(), end: target);
    await _animation.forward(from: 0);
    if (mounted) widget.onZoomChanged(_isZoomed);
  }

  @override
  void dispose() {
    _animation.dispose();
    _transform.dispose();
    super.dispose();
  }

  Widget _copy(int pixels, {PlaceholderWidgetBuilder? placeholder}) =>
      CachedNetworkImage(
        imageUrl: sizedImageUrl(widget.image.url, pixels),
        cacheManager: ContentImageCache(),
        fit: BoxFit.contain,
        // Transparent images are mostly drawn for a white page.
        color: Colors.white,
        colorBlendMode: BlendMode.dstOver,
        placeholder: placeholder,
        errorWidget: (_, _, _) => const Center(
          child: Icon(
            Icons.broken_image_outlined,
            color: Colors.white54,
            size: 48,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final url = widget.image.url;
    // At least as large as in the post, however few pixels it has.
    final picture = SizedBox.expand(
      child: ContentNetworkImage.isSvg(url)
          ? Center(child: ContentNetworkImage(url: url))
          : _copy(
              2048,
              // The page's smaller copy is almost always cached.
              placeholder: (context, _) => _copy(
                (MediaQuery.sizeOf(context).width *
                        MediaQuery.devicePixelRatioOf(context))
                    .ceil(),
              ),
            ),
    );
    return GestureDetector(
      onTap: widget.onTap,
      onDoubleTapDown: (details) => _doubleTapPosition = details.localPosition,
      onDoubleTap: _toggleZoom,
      // Flicking the picture away closes it.
      onVerticalDragUpdate: _isZoomed
          ? null
          : (details) => setState(() => _drag += details.delta.dy),
      onVerticalDragEnd: _isZoomed
          ? null
          : (details) {
              final speed = details.primaryVelocity?.abs() ?? 0;
              if (_drag.abs() > 110 || speed > 900) {
                Navigator.of(context).pop();
              } else {
                setState(() => _drag = 0);
              }
            },
      child: Transform.translate(
        offset: Offset(0, _drag),
        child: InteractiveViewer(
          transformationController: _transform,
          maxScale: 8,
          panEnabled: _isZoomed,
          onInteractionEnd: (_) {
            setState(() {});
            widget.onZoomChanged(_isZoomed);
          },
          child: widget.isCurrent
              ? Hero(tag: widget.image, child: picture)
              : picture,
        ),
      ),
    );
  }
}
