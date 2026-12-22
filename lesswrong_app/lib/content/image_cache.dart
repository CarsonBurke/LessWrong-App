import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Images from posts, kept on the device.
///
/// Larger and longer-lived than the package's default, because saved posts
/// rely on it when offline.
class ContentImageCache extends CacheManager with ImageCacheManager {
  factory ContentImageCache() => _instance;

  ContentImageCache._()
    : super(
        Config(
          'contentImages',
          stalePeriod: const Duration(days: 120),
          maxNrOfCacheObjects: 3000,
        ),
      );

  static final ContentImageCache _instance = ContentImageCache._();
}
