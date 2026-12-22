import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/app/router.dart';
import 'package:lesswrong_app/compose/comment_composer.dart';
import 'package:lesswrong_app/compose/markdown_sheet.dart';
import 'package:lesswrong_app/compose/widgets/edit_notices.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/fake_site.dart';

void main() {
  setUpAll(loadAppFonts);

  const key = DraftKey.post('p');
  const page = '/compose/post?id=p';

  /// A site whose one post reads [markdown].
  FakeSite site({
    String markdown = 'On the site',
    bool isDraft = false,
    Json original = const {'type': 'markdown', 'data': ''},
    String? url,
  }) => FakeSite(
    overrides: {
      'Comment._id': 'c',
      'Comment.postId': 'p',
      'User._id': testUser.id,
      'Post.title': 'Title',
      'Post.draft': isDraft,
      'Post.url': url,
      'Post.tags': const <Object>[],
      'Post.submitToFrontpage': true,
      'Revision.markdown': markdown,
      'Revision.originalContents': original,
    },
  );

  DraftStore drafts() => getIt(param1: 'me');

  /// What is kept of a post that read [markdown] on the site.
  String baseOf(String markdown) =>
      jsonEncode(PostDraft(title: 'Title', markdown: markdown).toLocalJson());

  Future<void> keep(WidgetTester tester, String markdown, {String? base}) =>
      tester.runAsync(
        () => drafts().write(
          key,
          jsonEncode(
            PostDraft(title: 'Title', markdown: markdown).toLocalJson(),
          ),
          base: base == null ? null : baseOf(base),
        ),
      );

  FilledButton button(WidgetTester tester, String label) =>
      tester.widget(find.widgetWithText(FilledButton, label));

  Future<void> save(WidgetTester tester) async {
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.settle();
    // How it is published can be changed with it.
    await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
    await tester.settle();
  }

  testWidgets('a post published since stays public', (tester) async {
    await tester.startApp(site());
    await keep(tester, 'On the phone', base: 'On the site');
    await tester.go(page);
    expect(find.text('On the phone'), findsOneWidget);
    expect(
      find.text('Changes you had not saved were brought back.'),
      findsOneWidget,
    );
    expect(button(tester, 'Save').onPressed, isNotNull);
    await tester.tap(find.byType(PopupMenuButton<VoidCallback>));
    await tester.settle();
    expect(find.text('Link post'), findsOneWidget);
    expect(find.text('Save draft'), findsNothing);
    await tester.stopApp();
  });

  testWidgets('two versions are for the writer to choose from', (tester) async {
    await tester.startApp(site(markdown: 'Newer'));
    await keep(tester, 'On the phone', base: 'Older');
    await tester.go(page);
    expect(button(tester, 'Save').onPressed, isNull);
    await tester.tap(find.text('Use mine'));
    await tester.settle();
    expect(find.text('On the phone'), findsOneWidget);
    expect(button(tester, 'Save').onPressed, isNotNull);
    final kept = await tester.runAsync(() => drafts().find(key));
    expect(kept!.base, baseOf('Newer'), reason: 'not to be asked again');
    await tester.stopApp();
  });

  testWidgets('the version on the site can be chosen too', (tester) async {
    await tester.startApp(site(markdown: 'Newer'));
    await keep(tester, 'On the phone', base: 'Older');
    await tester.go(page);
    await tester.tap(find.text('Use the site’s'));
    await tester.settle();
    expect(find.textContaining('Newer'), findsOneWidget, reason: 'to look at');
    expect(find.text('On the phone'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Use the site’s'));
    await tester.settle();
    expect(find.text('Newer'), findsOneWidget);
    expect(await tester.runAsync(() => drafts().find(key)), isNull);
    await tester.stopApp();
  });

  testWidgets('what only the site changed is kept', (tester) async {
    await tester.startApp(site(markdown: 'Older', url: 'https://a.b'));
    await keep(tester, 'On the phone', base: 'Older');
    await tester.go(page);
    expect(find.text('On the phone'), findsOneWidget);
    expect(find.text('https://a.b'), findsOneWidget);
    expect(button(tester, 'Save').onPressed, isNotNull);
    await tester.stopApp();
  });

  testWidgets('what Markdown cannot hold is left to the site', (tester) async {
    await tester.startApp(
      site(original: const {'type': 'lexical', 'data': '<p>Text</p>'}),
    );
    await tester.go(page);
    expect(find.byType(SiteOnlyView), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Copy your unsent changes'), findsNothing);
    await tester.stopApp();
  });

  testWidgets('a new post is a draft before it is public', (tester) async {
    final fake = site();
    await tester.startApp(fake);
    await tester.go('/compose/post');
    await tester.enterText(find.byType(TextField).first, 'New');
    await tester.enterText(find.byType(TextField).last, 'Text');
    fake.requests.clear();
    await tester.tap(find.widgetWithText(FilledButton, 'Publish'));
    await tester.settle();
    await tester.tap(find.widgetWithText(FilledButton, 'Publish').last);
    await tester.settle();
    expect(
      fake.requests.where((name) => name.endsWith('Post')).take(2),
      ['CreatePost', 'UpdatePost'],
    );
    expect(await tester.runAsync(() => drafts().all()), isEmpty);
    await tester.stopApp();
  });

  testWidgets('changes are not discarded on one tap', (tester) async {
    await tester.startApp(site());
    await keep(tester, 'On the phone', base: 'On the site');
    await tester.go(page);
    await tester.tap(find.text('Discard them'));
    await tester.settle();
    await tester.tap(find.text('Cancel'));
    await tester.settle();
    expect(find.text('On the phone'), findsOneWidget);
    await tester.tap(find.text('Discard them'));
    await tester.settle();
    await tester.tap(find.widgetWithText(FilledButton, 'Discard'));
    await tester.settle();
    expect(find.text('On the site'), findsOneWidget);
    await tester.stopApp();
  });

  testWidgets('what the site got while editing is not replaced', (
    tester,
  ) async {
    final fake = site();
    await tester.startApp(fake);
    await tester.go(page);
    await tester.enterText(find.byType(TextField).last, 'On the phone');
    fake.overrides['Revision.markdown'] = 'Newer';
    fake.requests.clear();
    await save(tester);
    expect(fake.requests, isNot(contains('UpdatePost')));
    expect(find.text('Use mine'), findsOneWidget);
    await tester.tap(find.text('Use mine'));
    await tester.settle();
    await save(tester);
    expect(fake.requests, contains('UpdatePost'));
    await tester.stopApp();
  });

  testWidgets('a post taken back while editing is not published', (
    tester,
  ) async {
    final fake = site();
    await tester.startApp(fake);
    await tester.go(page);
    await tester.enterText(find.byType(TextField).last, 'On the phone');
    fake.overrides['Post.draft'] = true;
    fake.requests.clear();
    await save(tester);
    expect(fake.requests, isNot(contains('UpdatePost')));
    expect(find.widgetWithText(FilledButton, 'Publish'), findsOneWidget);
    expect(find.text('On the phone'), findsOneWidget);
    await tester.stopApp();
  });

  testWidgets('each new post is a draft of its own', (tester) async {
    await tester.startApp(site());
    for (final title in ['First', 'Second']) {
      await tester.go('/you');
      unawaited(rootNavigatorKey.currentContext!.push('/compose/post'));
      await tester.settle();
      expect(find.text('First'), findsNothing);
      await tester.enterText(find.byType(TextField).first, title);
      rootNavigatorKey.currentContext!.pop();
      await tester.settle();
      expect(find.text('Kept in your drafts on this phone.'), findsOneWidget);
    }
    await tester.go('/drafts');
    expect(find.text('Second'), findsOneWidget);
    await tester.tap(find.text('First'));
    await tester.settle();
    expect(find.widgetWithText(TextField, 'First'), findsOneWidget);
    await tester.stopApp();
  });

  testWidgets('a post being saved is not left behind', (tester) async {
    final fake = site();
    await tester.startApp(fake);
    await tester.go('/you');
    unawaited(rootNavigatorKey.currentContext!.push('/compose/post'));
    await tester.settle();
    await tester.enterText(find.byType(TextField).first, 'New');
    final answer = Completer<void>();
    fake.hold = answer.future;
    await tester.tap(find.byType(PopupMenuButton<VoidCallback>));
    await tester.settle();
    await tester.tap(find.text('Save draft'));
    await tester.settle();
    await tester.binding.handlePopRoute();
    await tester.settle();
    expect(find.text('Still saving…'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'New'), findsOneWidget);
    answer.complete();
    await tester.settle();
    await tester.binding.handlePopRoute();
    await tester.settle();
    expect(find.byType(TextField), findsNothing);
    expect(await tester.runAsync(() => drafts().all()), isEmpty);
    await tester.stopApp();
  });

  testWidgets('a linked address is one that works', (tester) async {
    await tester.startApp(site());
    await tester.go('/compose/post');
    Future<void> link(String address) async {
      await tester.tap(find.byType(PopupMenuButton<VoidCallback>));
      await tester.settle();
      await tester.tap(find.text('Link post'));
      await tester.settle();
      await tester.enterText(find.byType(TextField).last, address);
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.settle();
    }

    await link('not an address');
    expect(find.text('Enter the address of a web page.'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.settle();
    await link('example.com/article');
    expect(find.text('https://example.com/article'), findsOneWidget);
    await tester.stopApp();
  });

  group('a comment', () {
    /// Opens the sheet and types [text]. What it returns goes to [onSent].
    Future<void> write(
      WidgetTester tester,
      String text, {
      required ValueChanged<Comment?> onSent,
    }) async {
      unawaited(
        showCommentComposer(
          rootNavigatorKey.currentContext!,
          const ComposeComment(postId: 'p'),
        ).then(onSent),
      );
      await tester.settle();
      await tester.enterText(find.byType(TextField).last, text);
      await tester.pump();
    }

    testWidgets('sent from a closed sheet still arrives', (tester) async {
      final fake = site();
      await tester.startApp(fake);
      final answer = Completer<void>();
      fake.hold = answer.future;
      Comment? sent;
      await write(tester, 'Hello', onSent: (comment) => sent = comment);
      await tester.tap(find.widgetWithText(FilledButton, 'Post'));
      await tester.pump();
      Navigator.of(tester.element(find.byType(TextField).last)).pop();
      await tester.settle();
      expect(sent, isNull);
      answer.complete();
      await tester.settle();
      expect(sent?.id, 'c');
      expect(find.text('Sent.'), findsOneWidget);
      expect(await tester.runAsync(() => drafts().all()), isEmpty);
      await tester.stopApp();
    });

    testWidgets('is not offered again while it is being sent', (tester) async {
      final fake = site();
      await tester.startApp(fake);
      final answer = Completer<void>();
      fake.hold = answer.future;
      await write(tester, 'Hello', onSent: (_) {});
      // Long enough for it to have been kept.
      await tester.settle();
      await tester.tap(find.widgetWithText(FilledButton, 'Post'));
      await tester.pump();
      Navigator.of(tester.element(find.byType(TextField).last)).pop();
      await tester.settle();
      unawaited(
        showCommentComposer(
          rootNavigatorKey.currentContext!,
          const ComposeComment(postId: 'p'),
        ),
      );
      await tester.settle();
      expect(find.byType(MarkdownSheet<Comment>), findsOneWidget);
      expect(find.text('Hello'), findsNothing);
      expect(button(tester, 'Post').onPressed, isNull);
      answer.complete();
      await tester.settle();
      expect(find.text('Hello'), findsNothing);
      await tester.enterText(find.byType(TextField).last, 'Another');
      await tester.settle();
      final kept = await tester.runAsync(() => drafts().all());
      expect(kept!.single.text, 'Another');
      await tester.stopApp();
    });

    testWidgets('that arrived without an answer is not in its own way', (
      tester,
    ) async {
      final fake = site(markdown: 'Older');
      await tester.startApp(fake);
      await tester.runAsync(
        () => drafts().write(const DraftKey.edit('c'), 'Mine', base: 'Older'),
      );
      unawaited(
        showCommentComposer(
          rootNavigatorKey.currentContext!,
          const ComposeEdit(Comment(id: 'c')),
        ),
      );
      await tester.settle();
      expect(find.widgetWithText(TextField, 'Mine'), findsOneWidget);
      fake.overrides['Revision.markdown'] = 'Mine';
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.settle();
      expect(find.byType(MarkdownSheet<Comment>), findsNothing);
      expect(await tester.runAsync(() => drafts().all()), isEmpty);
      await tester.stopApp();
    });

    testWidgets('that fails from a closed sheet says so', (tester) async {
      final fake = site();
      await tester.startApp(fake);
      final answer = Completer<void>();
      fake.hold = answer.future;
      await write(tester, 'Hello', onSent: (_) {});
      await tester.tap(find.widgetWithText(FilledButton, 'Post'));
      await tester.pump();
      Navigator.of(tester.element(find.byType(TextField).last)).pop();
      await tester.settle();
      answer.completeError(http.ClientException('gone'));
      await tester.settle();
      expect(find.textContaining('Kept in your drafts'), findsOneWidget);
      final kept = await tester.runAsync(() => drafts().all());
      expect(kept!.single.text, 'Hello');
      await tester.stopApp();
    });

    testWidgets('is gone on with where it was begun', (tester) async {
      await tester.startApp(site());
      await tester.runAsync(
        () => drafts().write(
          const DraftKey.reply(postId: 'p', parentId: 'c'),
          'Half a thought',
        ),
      );
      await tester.go('/drafts');
      await tester.tap(find.text('Half a thought'));
      await tester.settle();
      expect(find.byType(MarkdownSheet<Comment>), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Half a thought'), findsOneWidget);
      await tester.stopApp();
    });

    testWidgets('changed on the site while editing is not replaced', (
      tester,
    ) async {
      final fake = site(markdown: 'Older');
      await tester.startApp(fake);
      await tester.runAsync(
        () => drafts().write(const DraftKey.edit('c'), 'Mine', base: 'Older'),
      );
      await tester.go('/drafts');
      await tester.tap(find.text('Mine'));
      await tester.settle();
      fake.overrides['Revision.markdown'] = 'Newer';
      fake.requests.clear();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.settle();
      expect(fake.requests, hasLength(1), reason: 'it only looked');
      expect(find.text('Use mine'), findsOneWidget);
      await tester.stopApp();
    });
  });
}
