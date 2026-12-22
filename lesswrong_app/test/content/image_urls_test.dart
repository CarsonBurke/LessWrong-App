import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/content/image_urls.dart';

void main() {
  const host = 'https://res.cloudinary.com/lesswrong-2-0/image/upload';

  test('asks for the smallest standard width that will do', () {
    expect(
      sizedImageUrl('$host/v1/a.png', 700),
      '$host/f_auto,q_auto,c_limit,w_1080/v1/a.png',
    );
    expect(
      sizedImageUrl('$host/f_auto,q_auto/v1/a.png', 9000),
      '$host/f_auto,q_auto,c_limit,w_2048/v1/a.png',
    );
  });

  test('leaves alone what it cannot or should not change', () {
    for (final url in [
      'https://example.com/a.png',
      '$host/c_fill,w_10/v1/a.png',
      '$host/v1/a.gif',
    ]) {
      expect(sizedImageUrl(url, 320), url);
    }
  });
}
