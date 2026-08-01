import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/post/widgets/post_body_sliver.dart';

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
      expect(chunks.first, '<p>0</p><p>1</p><p>2</p>');
    });

    test('keeps a trailing partial chunk', () {
      final chunks = splitHtml('<p>a</p><p>b</p><p>c</p><p>d</p>');

      expect(chunks, hasLength(2));
      expect(chunks.last, '<p>d</p>');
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
  });
}
