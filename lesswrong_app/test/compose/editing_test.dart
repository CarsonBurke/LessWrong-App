import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/compose/widgets/edit_notices.dart';
import 'package:lesswrong_app/injection.dart';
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
}
