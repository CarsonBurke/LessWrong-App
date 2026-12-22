import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/comment/widgets/comment_meta.dart';
import 'package:lesswrong_app/comment/widgets/comment_tile.dart';
import 'package:lesswrong_app/feed/widgets/post_tile.dart';
import 'package:lesswrong_app/navigation/link_handling.dart';
import 'package:lesswrong_app/search/widgets/search_hit_tile.dart';
import 'package:lesswrong_app/voting/voting.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'support/app_harness.dart';
import 'support/fake_site.dart';

const _author = 'Bartholomew Featherstonehaugh-Longfellow';
const _post = 'aaaaaaaaaaaaaaaaa';

/// What lists of posts and comments say about each.
void main() {
  setUpAll(loadAppFonts);

  void usePhone(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(411, 890)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('a long name leaves room for the reading time', (tester) async {
    usePhone(tester);
    await tester.startApp(FakeSite());
    await tester.go('/w/forecasting');
    final meta = find.byType(PostMeta).first;
    final name = find.descendant(
      of: meta,
      matching: find.textContaining('Bartholomew'),
    );
    final minutes = find.descendant(
      of: meta,
      matching: find.textContaining('min'),
    );
    expect(minutes, findsOneWidget);
    expect(
      tester.renderObject<RenderParagraph>(minutes).didExceedMaxLines,
      isFalse,
    );
    expect(
      tester.renderObject<RenderParagraph>(name).didExceedMaxLines,
      isTrue,
    );
    await tester.stopApp();
  });

  testWidgets('a profile does not repeat whose it is', (tester) async {
    usePhone(tester);
    await tester.startApp(FakeSite(overrides: {'User._id': 'someone'}));
    await tester.go('/users/someone');
    final tile = find.byType(PostTile).first;
    expect(tile, findsOneWidget);
    expect(
      find.descendant(of: tile, matching: find.textContaining(_author)),
      findsNothing,
    );
    await tester.stopApp();
  });

  testWidgets('comments show karma, folded ones how they begin', (
    tester,
  ) async {
    usePhone(tester);
    await tester.startApp(FakeSite());
    await tester.go('/comments/$_post');
    final header = find.byType(CommentMeta).first;
    expect(
      find.descendant(of: header, matching: find.byType(KarmaCount)),
      findsOneWidget,
    );
    final tile = find.byType(CommentTile).first;
    final beginning = find.descendant(
      of: tile,
      matching: find.textContaining('Heading that is long enough'),
    );
    await tester.tapAt(tester.getTopLeft(header) + const Offset(300, 8));
    await tester.settle();
    expect(find.byType(CommentFooter), findsNothing);
    expect(beginning, findsOneWidget);
    expect(tester.widget<Text>(beginning).maxLines, 1);
    await tester.stopApp();
  });

  testWidgets('folded comments keep their spoilers', (tester) async {
    usePhone(tester);
    await tester.startApp(
      FakeSite(
        overrides: {
          'Revision.html':
              '<div class="spoilers"><p>The butler did it</p></div>',
        },
      ),
    );
    await tester.go('/comments/$_post');
    final header = find.byType(CommentMeta).first;
    await tester.tapAt(tester.getTopLeft(header) + const Offset(300, 8));
    await tester.settle();
    expect(find.byType(CommentFooter), findsNothing);
    expect(find.textContaining('butler'), findsNothing);
    expect(find.text('Spoiler'), findsWidgets);
    await tester.stopApp();
  });

  testWidgets('the buttons of a nested comment stay on one line', (
    tester,
  ) async {
    usePhone(tester);
    tester.view.physicalSize = const Size(360, 9000);
    await tester.startApp(
      FakeSite(
        overrides: {
          'Comment.baseScore': 123,
          'Comment.extendedScore': {'agreement': -45, 'agreementVoteCount': 60},
        },
      ),
    );
    await tester.go('/comments/$_post');
    final footers = find.byType(CommentFooter);
    expect(footers, findsNWidgets(4));
    for (var depth = 0; depth < 4; depth++) {
      final footer = footers.at(depth);
      double middleOf(Finder button) =>
          tester.getCenter(find.descendant(of: footer, matching: button)).dy;
      expect(
        middleOf(find.byIcon(Icons.more_horiz_rounded)),
        closeTo(middleOf(find.byIcon(Icons.reply_rounded)), 1),
      );
      expect(
        middleOf(find.byIcon(Icons.more_horiz_rounded)),
        closeTo(middleOf(find.byIcon(Icons.check_rounded)), 6),
        reason: 'at depth $depth',
      );
    }
    await tester.stopApp();
  });

  testWidgets('the home feed keeps clear of the status bar', (tester) async {
    usePhone(tester);
    tester.view
      ..padding = const FakeViewPadding(top: 40)
      ..viewPadding = const FakeViewPadding(top: 40);
    await tester.startApp(FakeSite());
    await tester.go('/home');
    await tester.drag(
      find.byType(CustomScrollView).first,
      const Offset(0, -500),
    );
    await tester.settle(2);
    expect(tester.getTopLeft(find.byType(CustomScrollView).first).dy, 40);
    await tester.stopApp();
  });

  testWidgets('the keyboard does not come back after a search result', (
    tester,
  ) async {
    usePhone(tester);
    await tester.startApp(FakeSite());
    await tester.go('/search');
    await tester.enterText(find.byType(TextField), 'map');
    await tester.settle(8);
    expect(tester.testTextInput.isVisible, isTrue);
    await tester.tap(find.byType(SearchHitTile).first);
    await tester.settle();
    expect(find.byType(SearchHitTile), findsNothing);
    await tester.binding.handlePopRoute();
    await tester.settle();
    expect(find.byType(SearchHitTile), findsWidgets);
    expect(tester.testTextInput.isVisible, isFalse);
    await tester.stopApp();
  });

  testWidgets('the discussion says who is answered', (tester) async {
    usePhone(tester);
    await tester.startApp(FakeSite());
    await tester.go('/discuss');
    await tester.tap(find.byType(Tab).last);
    await tester.settle();
    final reply = find.text('Reply to $_author').first;
    await tester.scrollUntilVisible(
      reply,
      300,
      scrollable: find
          .descendant(
            of: find.byType(CustomScrollView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(reply, findsOneWidget);
    await tester.stopApp();
  });

  testWidgets('the name of a lens leads to the page it belongs to', (
    tester,
  ) async {
    usePhone(tester);
    await tester.startApp(
      FakeSite(
        overrides: {
          'Query.tags': {'results': <Object?>[]},
          'MultiDocument.slug': 'guide',
        },
      ),
    );
    await tester.go('/w/guide');
    final bar = tester.widget<ChoiceBar<int>>(find.byType(ChoiceBar<int>));
    expect(bar.selected, greaterThan(0));
    await tester.stopApp();
  });

  testWidgets('settings lead to where links to the site open', (tester) async {
    usePhone(tester);
    final calls = <String>[];
    Object? isOn = false;
    void leaveAndReturn() => tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      LinkHandling.channel,
      (call) async {
        calls.add(call.method);
        return call.method == 'isOn' ? isOn : null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        LinkHandling.channel,
        null,
      ),
    );
    await tester.startApp(FakeSite());
    await tester.go('/settings');
    final row = find.text('Open LessWrong links here');
    await tester.scrollUntilVisible(
      row,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.settle(2);
    expect(find.textContaining('Choose this app'), findsOneWidget);
    await tester.tap(row);
    isOn = true;
    leaveAndReturn();
    await tester.settle(2);
    expect(calls, ['isOn', 'openSettings', 'isOn']);
    expect(find.textContaining('Choose this app'), findsNothing);

    // Before Android 12 there is no such page.
    isOn = null;
    leaveAndReturn();
    await tester.settle(2);
    expect(row, findsNothing);

    await tester.scrollUntilVisible(
      find.text('1.0.0 (1)'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.stopApp();
  });
}
