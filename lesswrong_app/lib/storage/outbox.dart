import 'dart:async';

import 'package:lesswrong_app/storage/draft_store.dart';

/// What is on its way to the site, wherever it was sent from.
///
/// A page can be left while it sends. Until that has ended, what is kept of
/// the text must not be offered again: sent twice, it would be there twice.
class Outbox {
  final Map<DraftKey, Future<void>> _sending = {};

  /// Runs [send], which ends with the draft gone or still kept.
  Future<T> send<T>(DraftKey key, Future<T> Function() send) async {
    final settled = Completer<void>();
    _sending[key] = settled.future;
    try {
      return await send();
    } finally {
      if (_sending[key] == settled.future) unawaited(_sending.remove(key));
      settled.complete();
    }
  }

  /// Completes, never with an error, once nothing is on its way for [key].
  Future<void> settled(DraftKey key) => _sending[key] ?? Future.value();
}
