import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/content/image_cache.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// What the site's editors are pointing to today. Absent until it has loaded,
/// and if there is nothing.
class SpotlightCard extends StatefulWidget {
  const SpotlightCard({super.key});

  @override
  State<SpotlightCard> createState() => _SpotlightCardState();
}

class _SpotlightCardState extends State<SpotlightCard> {
  final ResourceCubit<Spotlight?> _cubit = ResourceCubit(
    getIt<LibraryRepository>().watchSpotlight,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_cubit.load());
  }

  @override
  void dispose() {
    unawaited(_cubit.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: _cubit.stream,
    builder: (context, _) {
      final spotlight = _cubit.state.data;
      return AnimatedSize(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.topCenter,
        child: spotlight == null
            ? const SizedBox(width: double.infinity)
            : ReadableWidth(child: _Card(spotlight)),
      );
    },
  );
}

class _Card extends StatelessWidget {
  const _Card(this.spotlight);

  final Spotlight spotlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final imageId = spotlight.imageId;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.sm,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Card(
        child: InkWell(
          onTap: () => context.push(spotlight.location),
          child: Stack(
            children: [
              if (imageId != null)
                Positioned.fill(
                  left: 160,
                  child: ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: const LinearGradient(
                      colors: [Colors.transparent, Colors.black],
                      stops: [0, 0.8],
                    ).createShader,
                    child: CachedNetworkImage(
                      imageUrl: cloudinaryUrl(imageId, width: 640),
                      cacheManager: ContentImageCache(),
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FractionallySizedBox(
                      widthFactor: imageId == null ? 1 : 0.72,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            spotlight.title,
                            style: theme.textTheme.titleLarge,
                          ),
                          if (spotlight.subtitle.isNotEmpty)
                            Text(
                              spotlight.subtitle,
                              style: theme.textTheme.bodySmall,
                            ),
                          if (spotlight.html.isNotEmpty) ...[
                            const SizedBox(height: AppSpacing.sm),
                            IgnorePointer(
                              child: ClippedContent(
                                maxHeight: 84,
                                child: ContentView(
                                  spotlight.html,
                                  theme: ContentTheme.of(context).small,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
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
