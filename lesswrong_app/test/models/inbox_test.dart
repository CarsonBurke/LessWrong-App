import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/models/models.dart';

void main() {
  KarmaChange change(String? description) => KarmaChange.fromJson({
    '_id': 'v',
    'commentId': 'c',
    'postId': 'p',
    'postSlug': 'slug',
    'postTitle': 'A post',
    'description': description,
    'scoreChange': 3,
  }, isComment: true);

  test('a comment that earned karma reads as it was written', () {
    final comment = change(
      '> The map is not\n> the territory\n\nSee my notebook '
      '[https://example.com/a] on how much selection\nthere is [https://exam',
    );
    expect(
      comment.title,
      'The map is not the territory See my notebook on how much selection '
      'there is',
    );
    expect(comment.about, 'A post');
    expect(comment.location, '/posts/p/slug?commentId=c');
  });

  test('one without text goes by its post', () {
    expect(change('').title, 'A post');
    expect(change(null).about, isNull);
  });
}
