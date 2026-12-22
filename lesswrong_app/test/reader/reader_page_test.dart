import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/app/router.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/reader/widgets/reader_bars.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/fake_site.dart';

const _id = 'aaaaaaaaaaaaaaaaa';

final String _post = [
  '<p>See <a href="#far">the far part</a>.</p>',
  for (var index = 0; index < 60; index++)
    '<p>Paragraph $index. ${'words and more words ' * (index % 5 + 1)}</p>',
  '<h2 id="far">Far part</h2>',
  for (var index = 60; index < 90; index++)
    '<p>Paragraph $index. ${'words and more words ' * (index % 5 + 1)}</p>',
].join();

final Finder _menu = find.byType(AdaptiveTextSelectionToolbar);

void main() {
  setUpAll(loadAppFonts);

  Future<void> openPost(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1080, 2400)
      ..devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.startApp(FakeSite(overrides: {'Revision.html': _post}));
    await tester.go('/bookmarks');
    unawaited(
      GoRouter.of(
        rootNavigatorKey.currentContext!,
      ).push('/posts/$_id/a-post'),
    );
    await tester.settle();
  }

  ScrollPosition page(WidgetTester tester) => tester
      .state<ScrollableState>(
        find
            .descendant(
              of: find.byType(CustomScrollView).last,
              matching: find.byType(Scrollable),
            )
            .first,
      )
      .position;

  bool areBarsVisible(WidgetTester tester) => tester
      .widget<ReaderBottomBar>(find.byType(ReaderBottomBar))
      .isVisible
      .value;

  Finder paragraph(int index) =>
      find.textContaining('Paragraph $index.', findRichText: true);

  Future<void> drag(WidgetTester tester, double distance) async {
    final gesture = await tester.startGesture(const Offset(200, 500));
    // What it takes for the touch to be a drag.
    await gesture.moveBy(Offset(0, distance.sign * 20));
    for (var moved = 0.0; moved < distance.abs(); moved += 4) {
      await gesture.moveBy(Offset(0, distance.sign * 4));
      await tester.pump(const Duration(milliseconds: 16));
    }
    // Held still, so that it does not fling.
    await tester.pump(const Duration(milliseconds: 200));
    await gesture.up();
    await tester.settle(2);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.settle();
  }

  testWidgets('the bars go once one scrolls on, and return', (tester) async {
    await openPost(tester);
    await drag(tester, -300);
    expect(areBarsVisible(tester), isFalse);
    await drag(tester, 12);
    expect(areBarsVisible(tester), isFalse, reason: 'a small correction');
    await drag(tester, 60);
    expect(areBarsVisible(tester), isTrue);
    await drag(tester, -12);
    expect(areBarsVisible(tester), isTrue, reason: 'a small correction');
    await drag(tester, -60);
    expect(areBarsVisible(tester), isFalse);

    await tester.tapAt(const Offset(200, 400));
    await tester.settle(2);
    expect(areBarsVisible(tester), isTrue, reason: 'the text was tapped');
    await tester.stopApp();
  });

  testWidgets('back returns to where a link was followed from', (tester) async {
    await openPost(tester);
    await drag(tester, -100);
    final before = page(tester).pixels;
    await tester.tapOnText(find.textRange.ofSubstring('the far part'));
    await tester.settle();
    expect(page(tester).pixels, greaterThan(before + 1000));
    expect(areBarsVisible(tester), isTrue);

    await back(tester);
    expect(page(tester).pixels, closeTo(before, 2));

    await back(tester);
    expect(find.byType(ReaderBottomBar), findsNothing);
    await tester.stopApp();
  });

  testWidgets('back leaves once one has read on from a link', (tester) async {
    await openPost(tester);
    await tester.tapOnText(find.textRange.ofSubstring('the far part'));
    await tester.settle();
    for (var screen = 0; screen < 5; screen++) {
      await drag(tester, -440);
    }
    await back(tester);
    expect(find.byType(ReaderBottomBar), findsNothing);
    await tester.stopApp();
  });

  testWidgets('back lets go of the selection first', (tester) async {
    await openPost(tester);
    await drag(tester, -200);
    final target = paragraph(2);
    await tester.longPressAt(tester.getTopLeft(target) + const Offset(40, 10));
    await tester.settle(2);
    expect(_menu, findsOneWidget);

    await back(tester);
    expect(_menu, findsNothing);
    expect(find.byType(ReaderBottomBar), findsOneWidget);

    await back(tester);
    expect(find.byType(ReaderBottomBar), findsNothing);
    await tester.stopApp();
  });

  testWidgets('back lets go of the selection before the search', (
    tester,
  ) async {
    await openPost(tester);
    final l10n = tester.element(find.byType(ReaderBottomBar)).l10n;
    await tester.tap(find.byTooltip(l10n.more).first);
    await tester.settle(3);
    await tester.tap(find.text(l10n.readerFind));
    await tester.settle(3);
    await tester.longPressAt(
      tester.getTopLeft(paragraph(3)) + const Offset(40, 10),
    );
    await tester.settle(2);
    expect(_menu, findsOneWidget);
    await back(tester);
    expect(find.byType(ReaderBottomBar), findsNothing, reason: 'searching');
    await back(tester);
    expect(find.byType(ReaderBottomBar), findsOneWidget);
    await tester.stopApp();
  });
}
