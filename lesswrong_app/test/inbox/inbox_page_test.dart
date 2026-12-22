import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/app/router.dart';

import '../support/app_harness.dart';
import '../support/fake_site.dart';

void main() {
  setUpAll(loadAppFonts);

  testWidgets('conversations begun elsewhere are there on coming back', (
    tester,
  ) async {
    final site = FakeSite();
    await tester.startApp(site);
    await tester.go('/inbox');
    int loads() =>
        site.requests.where((name) => name == 'Conversations').length;
    expect(loads(), 1);
    unawaited(rootNavigatorKey.currentContext!.push('/users/ada'));
    await tester.settle();
    expect(loads(), 1);
    rootNavigatorKey.currentContext!.pop();
    await tester.settle();
    expect(loads(), 2);
    await tester.stopApp();
  });
}
