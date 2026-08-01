import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/post/widgets/post_body_sliver.dart';

import '../../helpers/helpers.dart';

void main() {
  group('splitHtml', () {
    test('returns nothing for empty markup', () {
      expect(splitHtml(''), isEmpty);
      expect(splitHtml('   \n  '), isEmpty);
    });

    test('groups top-level nodes into chunks', () {
      final chunks = splitHtml(
        List.generate(htmlChunkSize * 2, (i) => '<p>$i</p>').join(),
      );

      expect(chunks, hasLength(2));
      expect(
        chunks.first,
        List.generate(htmlChunkSize, (i) => '<p>$i</p>').join(),
      );
    });

    test('keeps a trailing partial chunk', () {
      final chunks = splitHtml(
        List.generate(htmlChunkSize + 1, (i) => '<p>$i</p>').join(),
      );

      expect(chunks, hasLength(2));
      expect(chunks.last, '<p>$htmlChunkSize</p>');
    });

    test('never splits a node across chunks', () {
      final chunks = splitHtml(
        '<div><p>nested</p><p>content</p></div><p>a</p><p>b</p><p>c</p>',
      );

      expect(chunks.first, contains('<div><p>nested</p><p>content</p></div>'));
      expect(chunks.join(), contains('<p>c</p>'));
    });

    test('preserves bare text nodes', () {
      expect(splitHtml('plain text').join(), contains('plain text'));
    });

    testWidgets('does not collapse percentage-width figure captions', (
      tester,
    ) async {
      await tester.pumpApp(
        const Scaffold(
          body: SizedBox(
            width: 320,
            child: CustomScrollView(
              slivers: [
                PostBodySliver(
                  html:
                      '<figure style="width:26.123%">\n'
                      '<figcaption><p>Alex Pretti, 2024.</p></figcaption>\n'
                      '</figure>',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();

      final caption = find.text('Alex Pretti, 2024.', findRichText: true);
      expect(caption, findsOneWidget);
      expect(tester.getSize(caption).width, greaterThan(100));
      expect(tester.getSize(caption).height, lessThan(100));
    });
  });
}
