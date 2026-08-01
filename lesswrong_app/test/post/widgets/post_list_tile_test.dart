// Tests state the values they assert on, even when those match a
// fixture or API default, and verify() needs the exact argument list.
// ignore_for_file: avoid_redundant_argument_values

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/post/widgets/karma_badge.dart';
import 'package:lesswrong_app/post/widgets/post_list_tile.dart';

import '../../helpers/helpers.dart';

void main() {
  group('PostListTile', () {
    testWidgets('shows the title, karma and metadata', (tester) async {
      await tester.pumpApp(
        Scaffold(
          body: PostListTile(
            post: buildPost(
              title: 'Sample post',
              authorName: 'Author',
              baseScore: 42,
              commentCount: 3,
              wordCount: 500,
            ),
            onTap: () {},
          ),
        ),
      );

      expect(find.text('Sample post'), findsOneWidget);
      expect(find.text('42'), findsOneWidget);
      expect(
        find.textContaining('Author'),
        findsOneWidget,
      );
      expect(find.textContaining('3 comments'), findsOneWidget);
      expect(find.textContaining('2 min read'), findsOneWidget);
    });

    testWidgets('pluralises a single comment', (tester) async {
      await tester.pumpApp(
        Scaffold(
          body: PostListTile(
            post: buildPost(commentCount: 1),
            onTap: () {},
          ),
        ),
      );

      expect(find.textContaining('1 comment'), findsOneWidget);
      expect(find.textContaining('1 comments'), findsNothing);
    });

    testWidgets('omits reading time when the length is unknown', (
      tester,
    ) async {
      await tester.pumpApp(
        Scaffold(
          body: PostListTile(
            post: buildPost(wordCount: 0),
            onTap: () {},
          ),
        ),
      );

      expect(find.textContaining('min read'), findsNothing);
    });

    testWidgets('reports taps', (tester) async {
      var taps = 0;
      await tester.pumpApp(
        Scaffold(
          body: PostListTile(post: buildPost(), onTap: () => taps++),
        ),
      );

      await tester.tap(find.byType(PostListTile));
      expect(taps, 1);
    });

    testWidgets('announces the badge as karma, not a bare number', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();

      await tester.pumpApp(
        Scaffold(
          body: PostListTile(post: buildPost(baseScore: 42), onTap: () {}),
        ),
      );

      expect(find.byType(KarmaBadge), findsOneWidget);
      expect(
        tester.getSemantics(find.byType(PostListTile)).label,
        contains('42 karma'),
      );
      handle.dispose();
    });
  });
}
