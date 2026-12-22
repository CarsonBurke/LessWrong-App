import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// The sound of narrations, kept on the device: about an hour and a half of
/// what was heard last, which comes to some 90 MB.
class NarrationCache extends CacheManager {
  factory NarrationCache() => _instance;

  NarrationCache._()
    : super(
        Config(
          'narrations',
          stalePeriod: const Duration(days: 30),
          maxNrOfCacheObjects: 60,
        ),
      );

  static final NarrationCache _instance = NarrationCache._();
}
