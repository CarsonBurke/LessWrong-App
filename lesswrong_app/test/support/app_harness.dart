import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/app/app.dart';
import 'package:lesswrong_app/app/router.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/settings/cubit/settings_cubit.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import 'fake_site.dart';
import 'test_database.dart';

final testUser = CurrentUser.fromJson(const {
  '_id': 'me',
  'displayName': 'Me',
  'slug': 'me',
  'karma': 5000,
  'createdAt': '2015-01-02T03:04:05.000Z',
  'acceptedTos': true,
});

/// Text in tests is made of squares unless real fonts are loaded, which would
/// say nothing about whether it fits.
Future<void> loadAppFonts() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  final manifest = jsonDecode(
    await rootBundle.loadString('FontManifest.json'),
  ) as List;
  for (final family in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(family['family'] as String);
    for (final font in (family['fonts'] as List).cast<Map<String, dynamic>>()) {
      loader.addFont(rootBundle.load(font['asset'] as String));
    }
    await loader.load();
  }
}

extension AppHarness on WidgetTester {
  /// Starts the whole app against [site].
  Future<void> startApp(
    FakeSite site, {
    bool isSignedIn = true,
    AppSettings settings = const AppSettings(),
  }) async {
    // Where downloaded images go. The test binding refuses all downloads.
    final directory = Directory.systemTemp.createTempSync('lesswrong_app');
    addTearDown(() => directory.deleteSync(recursive: true));
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => directory.path,
    );
    connectivity(const ['wifi']);
    await runAsync(_serveImages);
    PackageInfo.setMockInitialValues(
      appName: 'LessWrong',
      packageName: 'app',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );
    SharedPreferences.setMockInitialValues({
      SettingsCubit.storageKey: jsonEncode(settings.toJson()),
      if (isSignedIn) 'currentUser': jsonEncode(testUser.toJson()),
    });
    FlutterSecureStorage.setMockInitialValues({
      if (isSignedIn) 'loginToken': 'token',
    });
    databaseFactoryOrNull = testDatabaseFactory;
    await runAsync(() async {
      await configureDependencies(
        api: site.api(),
        database: await openTestDatabase(),
      );
      await getIt<AuthRepository>().restore();
    });
    await pumpWidget(App(initialUser: isSignedIn ? testUser : null));
    await settle();
  }

  /// Has the device be connected in the ways given by [now], and then in those
  /// that arrive on [changes].
  void connectivity(List<String> now, {Stream<List<String>>? changes}) {
    binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'),
        (_) async => now,
      )
      ..setMockStreamHandler(
        const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
        MockStreamHandler.inline(
          onListen: (_, events) {
            changes?.listen(events.success);
          },
        ),
      );
  }

  /// Answers every download with a picture. The test binding would refuse them.
  static Future<void> _serveImages() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final overrides = HttpOverrides.current;
    HttpOverrides.global = _LocalDownloads(server.port);
    addTearDown(() async {
      HttpOverrides.global = overrides;
      await server.close(force: true);
    });
    server.listen((request) {
      final isDrawing = request.uri.path.endsWith('.svg');
      request.response
        ..headers.contentType = isDrawing
            ? ContentType('image', 'svg+xml')
            : ContentType('image', 'png')
        ..add(isDrawing ? utf8.encode(_drawing) : base64Decode(_pixel));
      unawaited(request.response.close());
    });
  }

  static const _drawing =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 9 9">'
      '<path d="M0 0h9v9z"/></svg>';
  static const _pixel =
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwAD'
      'hgGAWjR9awAAAABJRU5ErkJggg==';

  /// Lets requests, isolates and animations finish. Some animations never do,
  /// so this cannot wait for all of them.
  Future<void> settle([int rounds = 6]) async {
    for (var round = 0; round < rounds; round++) {
      await runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 8)),
      );
      await pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> go(String location) async {
    GoRouter.of(rootNavigatorKey.currentContext!).go(location);
    await settle();
  }

  Future<void> stopApp() async {
    await pumpWidget(const SizedBox());
    await pump(const Duration(seconds: 30));
  }
}

/// Sends every request to this machine, whoever it is meant for.
class _LocalDownloads extends HttpOverrides {
  _LocalDownloads(this.port);

  final int port;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (_, _, _) =>
            Socket.startConnect(InternetAddress.loopbackIPv4, port);
}
