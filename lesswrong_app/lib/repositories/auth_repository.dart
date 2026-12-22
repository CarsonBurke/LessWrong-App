import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/web_session.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Signs in and out, and remembers the session.
///
/// The token lives in the platform keystore. The account document is not
/// secret and sits in ordinary preferences, so the app can start signed in
/// without waiting for the network.
class AuthRepository {
  AuthRepository({
    required this._api,
    required this._cache,
    required this._searches,
    required this._secureStorage,
    required this._preferences,
    required this._webSession,
  });

  /// Where the session is kept. A failure to read it may well pass, and by
  /// default would delete everything.
  static const secureStorage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.unlocked_this_device,
    ),
  );

  static const _tokenKey = 'loginToken';
  static const _userKey = 'currentUser';

  final LessWrongApi _api;
  final DocumentCache _cache;
  final SearchHistoryStore _searches;
  final FlutterSecureStorage _secureStorage;
  final SharedPreferences _preferences;
  final WebSession _webSession;

  /// Restores the previous session. Returns the user as last seen, or `null`
  /// when signed out.
  Future<CurrentUser?> restore() async {
    final session = await readSession(_secureStorage, _preferences);
    _api.token = session?.token;
    return session?.user;
  }

  /// The session as stored, for work done while the app itself is not running.
  static Future<({String token, CurrentUser user})?> readSession(
    FlutterSecureStorage secureStorage,
    SharedPreferences preferences,
  ) async {
    final String? token;
    try {
      token = await secureStorage.read(key: _tokenKey);
    } on PlatformException {
      // Either the keystore is busy, or the entry cannot be decrypted because
      // the app was restored onto a new device. Signing in again replaces it.
      return null;
    }
    final stored = preferences.getString(_userKey);
    if (token == null || stored == null) return null;
    return (
      token: token,
      user: CurrentUser.fromJson(
        (jsonDecode(stored) as Map).cast<String, dynamic>(),
      ),
    );
  }

  /// Signs in with a [login] that is a username or an email address.
  Future<CurrentUser> signIn(String login, String password) async {
    final data = await _api.mutate(
      r'''
mutation SignIn($login: String, $password: String) {
  login(username: $login, password: $password) { token }
}''',
      variables: {'login': login, 'password': password},
      requiresSignIn: false,
    );
    final token = data.object('login')?.stringOrNull('token');
    if (token == null) {
      throw const MalformedResponseException('No session token');
    }
    return adoptToken(token);
  }

  /// Starts a session from a [token] obtained elsewhere, such as the site's
  /// own sign-in page.
  Future<CurrentUser> adoptToken(String token) async {
    final previous = _api.token;
    _api.token = token;
    final CurrentUser user;
    try {
      user = await fetchCurrentUser() ?? (throw const NotSignedInException());
      await _storeToken(token);
    } on Object {
      _api.token = previous;
      rethrow;
    }
    await remember(user);
    await _cache.clear();
    return user;
  }

  Future<void> _storeToken(String token) async {
    try {
      await _secureStorage.write(key: _tokenKey, value: token);
    } on PlatformException {
      // The key it would be encrypted with is damaged, or was left behind on
      // another device. There is a new session to keep now, so the storage may
      // start over.
      await _secureStorage.write(
        key: _tokenKey,
        value: token,
        // Unlike those of [secureStorage], these reset it on error.
        aOptions: AndroidOptions.defaultOptions,
      );
    }
  }

  /// The account as the server sees it, or `null` if the session has ended.
  Future<CurrentUser?> fetchCurrentUser() async {
    final data = await _api.query(
      'query CurrentUser { __typename currentUser { ${CurrentUser.fields} } }',
      // A failure to look the user up is not the end of the session.
      isAllOrNothing: true,
    );
    final json = data.object('currentUser');
    return json == null ? null : CurrentUser.fromJson(json);
  }

  /// Keeps the account as last seen, for the next start.
  Future<void> remember(CurrentUser user) =>
      _preferences.setString(_userKey, jsonEncode(user.toJson()));

  /// Emails a link for choosing a new password. Also how someone who signed up
  /// through Google or GitHub gets a password in the first place.
  Future<void> requestPasswordReset(String email) async {
    final data = await _api.mutate(
      r'''
mutation ResetPassword($email: String) { resetPassword(email: $email) }''',
      variables: {'email': email},
      requiresSignIn: false,
    );
    // The site has only words for how it went.
    final outcome = data.stringOrNull('resetPassword') ?? '';
    if (outcome.startsWith('Failed')) throw RequestRejectedException(outcome);
  }

  /// Ends the session. The device forgets it first, and does so even if the
  /// server cannot be told.
  Future<void> signOut() async {
    final token = _api.token;
    await forget();
    if (token != null) unawaited(_endSession(token));
  }

  Future<void> _endSession(String token) async {
    try {
      await _api.signOut(token);
    } on ApiException {
      // Offline, or the session had already expired.
    }
  }

  Future<void> forget() async {
    _api.token = null;
    await Future.wait([
      _forgetToken(),
      _preferences.remove(_userKey),
      _cache.clear(),
      _searches.clear(),
      _webSession.clear(),
    ]);
  }

  Future<void> _forgetToken() async {
    try {
      await _secureStorage.delete(key: _tokenKey);
    } on PlatformException {
      // The keystore is out of order. Without the account that went with it,
      // what is left is never read again, and the server ends the session.
    }
  }
}
