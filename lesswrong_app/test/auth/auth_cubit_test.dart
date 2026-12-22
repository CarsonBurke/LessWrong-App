import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/cubit/auth_cubit.dart';
import 'package:lesswrong_app/auth/web_session.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/test_database.dart';

class _MockWebSession extends Mock implements WebSession {}

/// Holds a key that came from another device's backup, and is of no use here.
class _RestoredStorage extends Fake implements FlutterSecureStorage {
  bool isUsable = false;
  String? token;

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async => throw PlatformException(code: 'KeyStoreException');

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async =>
      isUsable ? token : throw PlatformException(code: 'BadPaddingException');

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    isUsable |= aOptions?.toMap()['resetOnError'] == 'true';
    if (!isUsable) throw PlatformException(code: 'BadPaddingException');
    token = value;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences preferences;
  late DocumentCache cache;
  late SearchHistoryStore searches;
  late LessWrongApi api;
  late AuthRepository auth;
  late AuthCubit cubit;

  /// What the server knows. `null` for a session that has ended.
  Json? account;
  late bool isOnline;
  late List<String?> tokens;
  late List<String?> cookies;

  /// Holds back answers about the account until completed.
  Completer<void>? hold;
  late bool isAccepting;
  late String resetOutcome;
  late bool isFailing;

  setUp(() async {
    account = {'_id': 'me', 'displayName': 'Me', 'slug': 'me'};
    isOnline = true;
    tokens = [];
    cookies = [];
    hold = null;
    isAccepting = false;
    resetOutcome = 'Successfully sent password reset email';
    isFailing = false;
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    final database = await openTestDatabase();
    cache = DocumentCache(database);
    searches = SearchHistoryStore(database);
    api = LessWrongApi(
      client: MockClient((request) async {
        if (!isOnline) throw http.ClientException('offline');
        final query = (jsonDecode(request.body) as Map)['query'] as String;
        tokens.add(request.headers['loginToken']);
        final Map<String, Object?> answer;
        if (query.contains('mutation SignIn')) {
          answer = {
            'data': {
              'login': {'token': 'secret'},
            },
          };
        } else if (query.contains('mutation SignOut')) {
          cookies.add(request.headers['Cookie']);
          answer = {
            'data': {
              'logout': {'token': null},
            },
          };
        } else if (query.contains('mutation ResetPassword')) {
          answer = {
            'data': {'resetPassword': resetOutcome},
          };
        } else if (query.contains('mutation') && isAccepting) {
          answer = {
            'data': {
              'updateUser': {
                'data': {'_id': 'me'},
              },
            },
          };
        } else if (query.contains('mutation')) {
          answer = {
            'errors': [
              {'message': 'No'},
            ],
          };
        } else {
          answer = {
            'data': {
              '__typename': 'Query',
              'currentUser': isFailing ? null : account,
            },
            if (isFailing)
              'errors': [
                {'message': 'Database is busy'},
              ],
          };
          await hold?.future;
        }
        return http.Response(
          jsonEncode(answer),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final webSession = _MockWebSession();
    when(webSession.clear).thenAnswer((_) async {});
    auth = AuthRepository(
      api: api,
      cache: cache,
      searches: searches,
      secureStorage: const FlutterSecureStorage(),
      preferences: preferences,
      webSession: webSession,
    );
    cubit = AuthCubit(auth, UsersRepository(api, CachedApi(api, cache)));
  });

  test('a session outlives the app', () async {
    await cubit.signIn('me', 'password');
    expect(cubit.state.user!.id, 'me');
    expect(tokens, [null, 'secret']);

    api.token = null;
    expect((await auth.restore())!.id, 'me');
    expect(api.token, 'secret');
  });

  test('signs in on a device restored from a backup', () async {
    final storage = _RestoredStorage();
    final webSession = _MockWebSession();
    when(webSession.clear).thenAnswer((_) async {});
    auth = AuthRepository(
      api: api,
      cache: cache,
      searches: searches,
      secureStorage: storage,
      preferences: preferences,
      webSession: webSession,
    );
    expect(await auth.restore(), isNull);
    await auth.signIn('me', 'password');
    expect((await auth.restore())!.id, 'me');
    expect(storage.token, 'secret');

    // What the keystore will not let go of is of no use without the account.
    await auth.signOut();
    expect(api.token, isNull);
    expect(await auth.restore(), isNull);
  });

  test('says so when no link for a new password was sent', () async {
    await cubit.requestPasswordReset('me@example.com');
    resetOutcome = 'Failed to send password reset email.';
    await expectLater(
      cubit.requestPasswordReset('me@example.com'),
      throwsA(isA<RequestRejectedException>()),
    );
  });

  test('signing out leaves nothing private on the device', () async {
    await cubit.signIn('me', 'password');
    await cache.write('inbox', {'private': true});
    await searches.add('something private');
    isOnline = false;
    await cubit.signOut();
    expect(cubit.state.isSignedIn, isFalse);
    expect(api.token, isNull);
    expect(await cache.read('inbox'), isNull);
    expect(await searches.recent(), isEmpty);
    expect(await auth.restore(), isNull);
    expect(preferences.getKeys(), isEmpty);
  });

  test('a token that does not work changes nothing', () async {
    account = null;
    await expectLater(
      cubit.signInWithToken('bad'),
      throwsA(isA<NotSignedInException>()),
    );
    expect(api.token, isNull);
    expect(await auth.restore(), isNull);
  });

  test('notices a session that has ended, but not a lost connection', () async {
    await cubit.signIn('me', 'password');
    isOnline = false;
    await cubit.refresh();
    expect(cubit.state.isSignedIn, isTrue);

    isOnline = true;
    account = null;
    await cubit.refresh();
    expect(cubit.state.isSignedIn, isFalse);
    expect(api.token, isNull);
  });

  test('does not mistake a failure for the end of a session', () async {
    await cubit.signIn('me', 'password');
    isFailing = true;
    await cubit.refresh();
    expect(cubit.state.isSignedIn, isTrue);
  });

  test('ends the session on the server too', () async {
    await cubit.signIn('me', 'password');
    await cubit.signOut();
    await pumpEventQueue();
    expect(cookies, ['loginToken=secret']);
  });

  test('a late answer does not undo what happened since', () async {
    await cubit.signIn('me', 'password');
    hold = Completer();
    isAccepting = true;
    final refresh = cubit.refresh();
    await pumpEventQueue();
    await cubit.updateSettings({'hideAFNonMemberInitialWarning': true});
    final changed = cubit.state;
    hold!.complete();
    await refresh;
    expect(cubit.state, changed);

    hold = Completer();
    final another = cubit.refresh();
    await pumpEventQueue();
    await cubit.signOut();
    hold!.complete();
    await another;
    expect(cubit.state.isSignedIn, isFalse);
    expect(preferences.getKeys(), isEmpty);
  });

  test('an old session that ended does not end the new one', () async {
    await cubit.signIn('me', 'password');
    hold = Completer();
    final ended = account;
    account = null;
    final refresh = cubit.refresh();
    await pumpEventQueue();
    final answering = hold!;
    hold = null;
    account = ended;
    await cubit.signOut();
    await cubit.signIn('me', 'password');
    answering.complete();
    await refresh;
    expect(cubit.state.isSignedIn, isTrue);
    expect(api.token, 'secret');
  });

  test('undoes a setting the server refuses', () async {
    await cubit.signIn('me', 'password');
    final before = cubit.state;
    final change = cubit.updateSettings({
      'hideAFNonMemberInitialWarning': true,
    });
    await expectLater(change, throwsA(isA<ApiException>()));
    expect(cubit.state, before);
  });
}
