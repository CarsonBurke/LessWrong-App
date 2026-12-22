import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/app/router.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/settings/widgets/appearance_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../support/app_harness.dart';
import '../support/fake_site.dart';

class _Launcher extends UrlLauncherPlatform {
  final List<String> opened = [];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(url);
    return true;
  }
}

void main() {
  testWidgets('a link cannot start any app it likes', (tester) async {
    final launcher = _Launcher();
    UrlLauncherPlatform.instance = launcher;
    await tester.startApp(FakeSite());
    final context = rootNavigatorKey.currentContext!;

    for (final link in const [
      'intent://pay#Intent;scheme=bank;end',
      'bank://pay?to=me',
      'file:///sdcard/a.html',
      'javascript:alert(1)',
      'tel:123',
    ]) {
      await openLink(context, link);
      await tester.settle(1);
      expect(find.text('Could not open the link.'), findsOneWidget);
    }
    expect(launcher.opened, isEmpty);

    await openLink(context, 'https://example.com/a');
    await openLink(context, 'mailto:someone@example.com');
    expect(launcher.opened, [
      'https://example.com/a',
      'mailto:someone@example.com',
    ]);
    await tester.stopApp();
  });

  testWidgets('a link from another app closes what was open on the page', (
    tester,
  ) async {
    await tester.startApp(FakeSite());
    showAppearanceSheet(rootNavigatorKey.currentContext!).ignore();
    await tester.settle();
    expect(find.byType(BottomSheet), findsOneWidget);

    await tester.binding.handlePushRoute(
      'https://www.lesswrong.com/posts/p/a-post',
    );
    await tester.settle();
    rootNavigatorKey.currentState!.pop();
    await tester.settle();
    expect(find.byType(BottomSheet), findsNothing);
    await tester.stopApp();
  });
}
