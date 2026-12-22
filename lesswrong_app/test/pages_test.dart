import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/settings/cubit/settings_cubit.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';

import 'support/app_harness.dart';
import 'support/fake_site.dart';

const _pages = [
  '/home',
  '/discuss',
  '/explore',
  '/inbox',
  '/you',
  '/posts/aaaaaaaaaaaaaaaaa/slug',
  '/s/sequence/p/aaaaaaaaaaaaaaaaa',
  '/comments/aaaaaaaaaaaaaaaaa',
  '/search?query=map',
  '/topics',
  '/w/forecasting',
  '/w/forecasting?lens=some-slug',
  '/w/forecasting/discussion',
  '/s/sequence',
  '/sequences/community',
  '/collections/rationality',
  '/best',
  '/review/2025',
  '/review/2023',
  '/archive',
  '/questions',
  '/events',
  '/groups/group',
  '/inbox/conversation',
  '/users/someone',
  '/users/me',
  '/bookmarks',
  '/saved',
  '/history',
  '/drafts',
  '/compose/post',
  '/compose/post?id=aaaaaaaaaaaaaaaaa',
  '/settings',
  '/settings/feed',
  '/settings/notifications',
  '/settings/subscriptions',
  '/sign-in',
  '/nonsense',
];

typedef _Device = ({
  Size size,
  double textScale,
  Locale locale,
  ReadingTheme theme,
  bool isSignedIn,
  bool isEvent,
});

/// Opens every page of the app and scrolls through it, on different devices,
/// and expects that nothing overflows or breaks.
void main() {
  setUpAll(loadAppFonts);

  const phone = (
    size: Size(411, 890),
    textScale: 1.0,
    locale: Locale('en'),
    theme: ReadingTheme.light,
    isSignedIn: true,
    isEvent: false,
  );
  final devices = <String, _Device>{
    'a phone': phone,
    'a small phone in Spanish, signed out': (
      size: const Size(320, 560),
      textScale: 1,
      locale: const Locale('es'),
      theme: ReadingTheme.sepia,
      isSignedIn: false,
      isEvent: false,
    ),
    'a phone with very large text': (
      size: const Size(360, 740),
      textScale: 2,
      locale: const Locale('en'),
      theme: ReadingTheme.black,
      isSignedIn: true,
      isEvent: true,
    ),
    'a phone on its side': (
      size: const Size(740, 360),
      textScale: 1.3,
      locale: const Locale('es'),
      theme: ReadingTheme.dark,
      isSignedIn: true,
      isEvent: true,
    ),
    'a tablet': (
      size: const Size(1280, 800),
      textScale: 1,
      locale: const Locale('en'),
      theme: ReadingTheme.dark,
      isSignedIn: true,
      isEvent: false,
    ),
  };

  for (final MapEntry(key: name, value: device) in devices.entries) {
    testWidgets('every page works on $name', (tester) async {
      tester.view
        ..physicalSize = device.size * 2
        ..devicePixelRatio = 2;
      tester.platformDispatcher
        ..textScaleFactorTestValue = device.textScale
        ..localesTestValue = [device.locale];
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      final problems = <String>{};
      var page = 'start';
      Future<void> visit() async {
        await tester.startApp(
          FakeSite(
            overrides: {
              'Collection.slug': 'rationality',
              if (device.isEvent) 'Post.isEvent': true,
            },
          ),
          isSignedIn: device.isSignedIn,
          settings: AppSettings(theme: device.theme),
        );
        for (final location in _pages) {
          page = location;
          await tester.go(location);
          for (var screen = 0; screen < 8; screen++) {
            final list = find.byType(Scrollable).hitTestable();
            if (list.evaluate().isEmpty) break;
            await tester.dragFrom(
              device.size.center(Offset.zero),
              Offset(0, -device.size.height * .4),
            );
            await tester.settle(1);
          }
          if (find.byType(AppErrorView).evaluate().isNotEmpty) {
            problems.add('$page: did not load');
          }
        }
        page = 'end';
        await tester.stopApp();
      }

      // Everything is collected, to see all that is wrong at once. Errors
      // nobody awaits go to the zone, and the others to the framework.
      final onError = FlutterError.onError;
      FlutterError.onError = (details) =>
          problems.add('$page: ${_describe(details)}');
      final visited = Completer<void>();
      final visiting = runZonedGuarded(
        () => visit().then(
          (_) => visited.complete(),
          onError: (Object error, StackTrace stack) {
            problems.add('$page: $error\n$stack');
            visited.complete();
          },
        ),
        (error, stack) => problems.add(
          '$page: ${error.toString().split('\n').first} ${_frames(stack)}',
        ),
      );
      unawaited(visiting);
      await visited.future;
      FlutterError.onError = onError;
      expect(problems, isEmpty, reason: problems.join('\n'));
    });
  }
}

/// The first line of an error, and the widget it is about.
String _describe(FlutterErrorDetails details) {
  final lines = details.toString().split('\n');
  final culprit = lines
      .where((line) => line.contains('file:///') && line.contains('/lib/'))
      .firstOrNull;
  final summary = details.exceptionAsString().split('\n').first;
  return '$summary ${culprit?.trim().split('/lib/').last ?? ''} '
      '${_frames(details.stack)}';
}

/// Where in the app an error came from.
String _frames(StackTrace? stack) => stack
    .toString()
    .split('\n')
    .where((line) => line.contains('package:lesswrong_app'))
    .take(3)
    .join(' < ');
