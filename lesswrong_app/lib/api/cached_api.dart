import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:lesswrong_app/api/graphql_document.dart';
import 'package:lesswrong_app/api/json.dart';
import 'package:lesswrong_app/api/lesswrong_api.dart';
import 'package:lesswrong_app/resource/snapshot.dart';
import 'package:lesswrong_app/storage/document_cache.dart';

/// A read-only GraphQL request.
class GraphqlQuery {
  GraphqlQuery(
    String operation, {
    Set<String> fragments = const {},
    this.variables = const {},
    this._cacheKey,
  }) : document = graphqlDocument(operation, fragments);

  final String document;
  final Map<String, Object?> variables;

  final String? _cacheKey;

  /// Identifies the response in the cache.
  ///
  /// Normally derived from the whole request, so that asking for one more
  /// field never returns a stored copy that lacks it. What the user saves has
  /// to be found by later versions of the app too, and gets a key of its own.
  late final String cacheKey =
      _cacheKey ??
      md5
          .convert(utf8.encode('$document\n${jsonEncode(variables)}'))
          .toString();
}

/// Reads through the on-device cache.
class CachedApi {
  CachedApi(this._api, this._cache);

  final LessWrongApi _api;
  final DocumentCache _cache;

  /// Yields the stored response, if any, and then the server's.
  ///
  /// Both are requested at once, so the cache can only make this faster. A
  /// network failure surfaces as a stream error after the stored copy, which
  /// lets a page keep showing it.
  Stream<Snapshot<Json>> watch(GraphqlQuery query) async* {
    final account = _api.token;
    final response = _api.query(query.document, variables: query.variables);
    // Until it is awaited below, a failure would count as unhandled.
    unawaited(response.then((_) {}, onError: (_) {}));

    final cached = await _cache.read(query.cacheKey);
    if (cached != null) {
      yield Snapshot(cached.json, cachedAt: cached.fetchedAt);
    }

    final json = await response;
    yield Snapshot(json);
    await _store(query, json, account);
  }

  /// Asks the server, storing the response for later.
  Future<Json> fetch(GraphqlQuery query) async {
    final account = _api.token;
    final json = await _api.query(query.document, variables: query.variables);
    await _store(query, json, account);
    return json;
  }

  /// Unless the [account] that asked has signed out since: the cache was
  /// emptied then, and should stay that way.
  Future<void> _store(GraphqlQuery query, Json json, String? account) async {
    if (_api.token == account) await _cache.write(query.cacheKey, json);
  }
}
