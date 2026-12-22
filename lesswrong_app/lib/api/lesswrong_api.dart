import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:http/http.dart' as http;
import 'package:lesswrong_app/api/api_config.dart';
import 'package:lesswrong_app/api/api_exception.dart';
import 'package:lesswrong_app/api/json.dart';

/// What the server said, and whether it failed to say all of it.
typedef ApiAnswer = ({Json data, bool isPartial});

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
  /// repeat. An answer with gaps in it is taken over none, unless
  /// [isAllOrNothing].
  Future<Json> query(
    String document, {
    Map<String, Object?> variables = const {},
    bool isAllOrNothing = false,
  }) async {
    final answer = await read(
      document,
      variables: variables,
      isAllOrNothing: isAllOrNothing,
    );
    return answer.data;
  }

  /// Like [query], but says whether the server left something out because it
  /// failed.
  Future<ApiAnswer> read(
    String document, {
    Map<String, Object?> variables = const {},
    bool isAllOrNothing = false,
  }) async {
    Future<ApiAnswer> attempt() =>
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
    Duration timeout = _timeout,
  }) async {
    if (requiresSignIn && !isSignedIn) throw const NotSignedInException();
    final answer = await _execute(
      document,
      variables,
      // Signing in can be tried again without a second thought.
      isChange: requiresSignIn,
      timeout: timeout,
    );
    return answer.data;
  }

  /// Ends the session of [token] on the server, which looks for it in a cookie
  /// here and not where every other request has it.
  Future<void> signOut(String token) => _execute(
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

  /// Fetches JSON that an answer refers to. It can be anywhere, so nothing is
  /// said about who is asking.
  Future<Json> fetchFile(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.isScheme('https')) {
      throw const MalformedResponseException('Not a secure address');
    }
    final http.Response response;
    try {
      response = await _client
          .get(uri, headers: {'User-Agent': ApiConfig.userAgent})
          .timeout(_timeout);
    } on Exception catch (error) {
      throw NetworkException('$error');
    }
    final decoded = await _decode(response);
    if (response.statusCode != 200 || decoded is! Map) {
      throw ServerException(
        response.statusCode,
        'HTTP ${response.statusCode}',
      );
    }
    return decoded.cast<String, dynamic>();
  }

  void close() => _client.close();

  Future<ApiAnswer> _execute(
    String document,
    Map<String, Object?> variables, {
    bool isAllOrNothing = false,
    bool isChange = false,
    Map<String, String> headers = const {},
    Duration timeout = _timeout,
  }) async {
    final decoded = await _post(
      ApiConfig.graphql,
      {'query': document, 'variables': variables},
      headers: headers,
      isChange: isChange,
      timeout: timeout,
    );
    if (decoded is! Map) {
      throw const MalformedResponseException('Expected a JSON object');
    }
    final envelope = decoded.cast<String, dynamic>();
    final data = envelope.object('data');
    final errors = envelope.objects('errors');

    // GraphQL can return partial data alongside errors, e.g. one hidden post
    // in a feed. Prefer what we got, but not without all of what was asked
    // for: a post's comments missing altogether would look like there are none.
    final hasData =
        !isAllOrNothing &&
        data != null &&
        data.values.every((value) => value != null);
    if (errors.isNotEmpty && !hasData) throw _rejection(errors.first);
    if (data == null) {
      throw const MalformedResponseException('Response had no data');
    }
    return (data: data, isPartial: errors.isNotEmpty);
  }

  Future<Object?> _post(
    Uri uri,
    Object body, {
    Map<String, String> headers = const {},
    bool isChange = false,
    Duration timeout = _timeout,
  }) async {
    // The session would go along to wherever a redirect led, and the site has
    // no reason to send one.
    final request = http.Request('POST', uri)
      ..followRedirects = false
      ..headers.addAll({
        'Accept': 'application/json',
        // Matched exactly by the server; a charset parameter, which the client
        // adds to string bodies, gets the request refused.
        'Content-Type': 'application/json',
        'User-Agent': ApiConfig.userAgent,
        'loginToken': ?token,
        ...headers,
      })
      ..bodyBytes = utf8.encode(jsonEncode(body));
    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
    } on Exception catch (error) {
      throw NetworkException(
        '$error',
        mayHaveArrived: isChange && !_isUnsent(error),
      );
    }

    final status = response.statusCode;
    if (status == 429 || status == 403) {
      final seconds = int.tryParse(response.headers['retry-after'] ?? '');
      throw ThrottledException(
        'HTTP $status',
        retryAfter: seconds == null ? null : Duration(seconds: seconds),
      );
    }
    return _decode(response);
  }

  static Future<Object?> _decode(http.Response response) async {
    final status = response.statusCode;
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

  /// Whether there was no connection to send anything over. When in doubt,
  /// there may have been.
  static bool _isUnsent(Exception error) =>
      error is SocketException &&
      const [
        'Failed host lookup',
        'Connection failed',
        'Connection refused',
      ].any(error.message.startsWith);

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
