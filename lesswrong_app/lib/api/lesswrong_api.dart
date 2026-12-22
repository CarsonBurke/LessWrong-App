import 'dart:async';
import 'dart:convert';
import 'dart:isolate';

import 'package:http/http.dart' as http;
import 'package:lesswrong_app/api/api_config.dart';
import 'package:lesswrong_app/api/api_exception.dart';
import 'package:lesswrong_app/api/json.dart';

/// Transport for LessWrong's public GraphQL and search endpoints.
///
/// Knows about HTTP, authentication and error translation, and nothing about
/// posts or comments: repositories own the documents and the parsing. Every
/// failure surfaces as an [ApiException].
class LessWrongApi {
  LessWrongApi({http.Client? client}) : _client = client ?? http.Client();

  static const _timeout = Duration(seconds: 25);

  /// Above this many bytes, JSON is decoded on another isolate so a large
  /// comment thread never costs a frame.
  static const int _isolateDecodeThreshold = 48 * 1024;

  final http.Client _client;

  /// The session token, or `null` when signed out. Owned by `AuthRepository`.
  String? token;

  bool get isSignedIn => token != null;

  /// Runs a read-only [document] and returns its `data` object.
  ///
  /// Reads are retried once on a dropped connection, since they are safe to
  /// repeat. Part of an answer is taken over none, unless [isAllOrNothing].
  Future<Json> query(
    String document, {
    Map<String, Object?> variables = const {},
    bool isAllOrNothing = false,
  }) async {
    Future<Json> attempt() =>
        _execute(document, variables, isAllOrNothing: isAllOrNothing);
    try {
      return await attempt();
    } on NetworkException {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      return attempt();
    }
  }

  /// Runs a mutation. Never retried: a comment must not be posted twice.
  Future<Json> mutate(
    String document, {
    Map<String, Object?> variables = const {},
    bool requiresSignIn = true,
  }) {
    if (requiresSignIn && !isSignedIn) throw const NotSignedInException();
    return _execute(document, variables);
  }

  /// Ends the session on the server, which looks for it in a cookie here and
  /// not where every other request has it.
  Future<void> signOut() => _execute(
    'mutation SignOut { logout { token } }',
    const {},
    headers: {'Cookie': 'loginToken=$token'},
  );

  /// Runs several search index queries in one round trip.
  Future<List<Json>> search(List<Json> queries) async {
    final decoded = await _post(ApiConfig.search, queries);
    if (decoded is! List) {
      throw const MalformedResponseException('Search did not return a list');
    }
    return jsonObjects(decoded);
  }

  void close() => _client.close();

  Future<Json> _execute(
    String document,
    Map<String, Object?> variables, {
    bool isAllOrNothing = false,
    Map<String, String> headers = const {},
  }) async {
    final decoded = await _post(ApiConfig.graphql, {
      'query': document,
      'variables': variables,
    }, headers: headers);
    if (decoded is! Map) {
      throw const MalformedResponseException('Expected a JSON object');
    }
    final envelope = decoded.cast<String, dynamic>();
    final data = envelope.object('data');
    final errors = envelope.objects('errors');

    // GraphQL can return partial data alongside errors, e.g. one hidden post
    // in a feed. Prefer what we got; only fail when nothing usable came back.
    final hasData =
        !isAllOrNothing &&
        data != null &&
        data.values.any((value) => value != null);
    if (errors.isNotEmpty && !hasData) throw _rejection(errors.first);
    if (data == null) {
      throw const MalformedResponseException('Response had no data');
    }
    return data;
  }

  Future<Object?> _post(
    Uri uri,
    Object body, {
    Map<String, String> headers = const {},
  }) async {
    final http.Response response;
    try {
      response = await _client
          .post(
            uri,
            headers: {
              'Accept': 'application/json',
              // Matched exactly by the server; a charset parameter, which
              // the client adds to string bodies, gets the request refused.
              'Content-Type': 'application/json',
              'User-Agent': ApiConfig.userAgent,
              'loginToken': ?token,
              ...headers,
            },
            body: utf8.encode(jsonEncode(body)),
          )
          .timeout(_timeout);
    } on Exception catch (error) {
      throw NetworkException('$error');
    }

    final status = response.statusCode;
    if (status == 429 || status == 403) {
      final seconds = int.tryParse(response.headers['retry-after'] ?? '');
      throw ThrottledException(
        'HTTP $status',
        retryAfter: seconds == null ? null : Duration(seconds: seconds),
      );
    }

    // Apollo reports validation failures as 400 with a normal error envelope,
    // so a JSON body is worth reading whatever the status.
    final isJson =
        response.headers['content-type']?.contains('json') ?? status == 200;
    if (!isJson) throw ServerException(status, 'HTTP $status');

    try {
      final bytes = response.bodyBytes;
      return bytes.length < _isolateDecodeThreshold
          ? jsonDecode(utf8.decode(bytes))
          : await Isolate.run(() => jsonDecode(utf8.decode(bytes)));
    } on FormatException catch (error) {
      if (status != 200) throw ServerException(status, 'HTTP $status');
      throw MalformedResponseException(error.message);
    }
  }

  ApiException _rejection(Json error) {
    final raw = error.string('message');
    final code = error.object('extensions')?.stringOrNull('code');
    if (raw.contains('app.missing_document') ||
        raw.contains('app.document_not_found') ||
        raw.contains('app.operation_not_allowed')) {
      return NotFoundException(raw);
    }
    return RequestRejectedException(_humanise(raw), code: code);
  }

  /// Some resolvers throw a JSON-encoded validation error; unwrap the part a
  /// person can read.
  String _humanise(String raw) {
    if (!raw.startsWith('{') && !raw.startsWith('[')) return raw;
    try {
      final decoded = jsonDecode(raw);
      final first = decoded is List ? decoded.firstOrNull : decoded;
      if (first is Map && first['message'] is String) {
        return first['message'] as String;
      }
    } on FormatException {
      // Not JSON after all.
    }
    return raw;
  }
}
