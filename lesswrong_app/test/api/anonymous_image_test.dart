import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/api/api.dart';

/// The pictures all have "Canary" as their maker, author or comment, and most
/// a place where they were taken.
void main() {
  Uint8List picture(String name) =>
      File('test/api/pictures/$name').readAsBytesSync();
  String text(Uint8List bytes) => latin1.decode(bytes);

  Future<List<(int, int, Uint8List)>> decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frames = <(int, int, Uint8List)>[];
    for (var index = 0; index < codec.frameCount; index++) {
      final ui.FrameInfo(:image) = await codec.getNextFrame();
      final pixels = await image.toByteData();
      frames.add((image.width, image.height, pixels!.buffer.asUint8List()));
      image.dispose();
    }
    codec.dispose();
    return frames;
  }

  for (final (name, width, height, frames) in [
    // On its side, which its notes say.
    ('jpeg.jpg', 16, 24, 1),
    ('progressive.jpg', 24, 16, 1),
    ('png.png', 24, 16, 1),
    ('gif.gif', 12, 8, 2),
    ('webp.webp', 24, 16, 1),
  ]) {
    testWidgets('$name looks the same without its notes', (tester) async {
      final original = picture(name);
      final clean = AnonymousImage(original).bytes;
      expect(text(original), contains('Canary'));
      expect(text(clean), isNot(contains('Canary')));
      await tester.runAsync(() async {
        final before = await decode(original);
        final after = await decode(clean);
        expect(after, hasLength(frames));
        for (final (index, (w, h, pixels)) in after.indexed) {
          expect((w, h), (width, height));
          expect(pixels, before[index].$3);
        }
      });
    });
  }

  for (final name in ['heic.heic', 'avif.avif']) {
    test('$name has its notes blanked and nothing moved', () {
      final original = picture(name);
      final clean = AnonymousImage(original).bytes;
      expect(text(original), contains('Canary'));
      expect(text(clean), isNot(contains('Canary')));
      expect(clean, hasLength(original.length));
    });
  }

  test('blanks the video in a HEIC', () {
    final video = [0, 0, 0, 14, ...ascii.encode('mpvdCanary')];
    final original = AnonymousImage(picture('heic.heic')).bytes;
    final clean = AnonymousImage(
      Uint8List.fromList([...original, ...video]),
    ).bytes;
    expect(text(clean), isNot(contains('Canary')));
    expect(clean.sublist(0, original.length), original);
  });

  test('refuses what it cannot clean', () {
    for (final bytes in [
      Uint8List(0),
      utf8.encode('<svg xmlns="http://www.w3.org/2000/svg"/>'),
      for (final file in Directory('test/api/pictures').listSync())
        (file as File).readAsBytesSync().sublist(0, 90),
    ]) {
      expect(() => AnonymousImage(bytes), throwsFormatException);
    }
  });
}
