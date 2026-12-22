import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';

void main() {
  test('excerpts are free of what is left of the markup', () {
    final post = Post.fromJson(const {
      '_id': 'p',
      'contents': {
        'plaintextDescription': '> Quoted\n * item[3]\n\nText - with 2*3 [a]',
      },
    });
    expect(post.excerpt, 'Quoted item Text - with 2*3 [a]');
    final ruled = Post.fromJson(const {
      '_id': 'p',
      'contents': {
        'plaintextDescription':
            'Title\n=====\n\nText -- more\n\n-----------\n\nEnd ********',
      },
    });
    expect(ruled.excerpt, 'Title Text -- more End');
  });

  test('hides authors who asked for it', () {
    const user = {'_id': 'u', 'displayName': 'U', 'slug': 'u'};
    expect(Post.fromJson(const {'_id': 'p', 'user': user}).author!.id, 'u');
    expect(
      Post.fromJson(
        const {'_id': 'p', 'user': user, 'hideAuthor': true},
      ).author,
      isNull,
    );
  });

  test('new comments are those after the last visit', () {
    Post post(int visited, int commented) => Post(
      id: 'p',
      commentCount: 1,
      lastVisitedAt: DateTime(2026, 1, visited),
      lastCommentedAt: DateTime(2026, 1, commented),
    );
    expect(post(1, 2).hasNewComments, isTrue);
    expect(post(2, 1).hasNewComments, isFalse);
  });

  test('notifications up to the last look count as read', () {
    AppNotification parse({required bool viewed}) => AppNotification.fromJson(
      {
        '_id': 'n',
        'type': 'newReply',
        'createdAt': '2026-01-02T00:00:00.000Z',
        'viewed': viewed,
      },
      seenUntil: DateTime.utc(2026, 1, viewed ? 1 : 2),
    );
    expect(parse(viewed: false).isRead, isTrue);
    expect(parse(viewed: true).isRead, isTrue);
    expect(
      AppNotification.fromJson(
        const {
          '_id': 'n',
          'type': 'newReply',
          'createdAt': '2026-01-02T00:00:00.000Z',
        },
        seenUntil: DateTime.utc(2026),
      ).isRead,
      isFalse,
    );
  });

  test('topic weights the app cannot express survive a round trip', () {
    const json = {
      'personalBlog': 'Hidden',
      'tags': [
        {'tagId': 'a', 'tagName': 'AI', 'filterMode': 'x0.5'},
        {'tagId': 'b', 'tagName': 'Bio', 'filterMode': 25},
      ],
    };
    final settings = FilterSettings.fromJson(json);
    expect(settings.weightOf('a'), TopicWeight.reduced);
    expect(settings.weightOf('b'), TopicWeight.boosted);
    expect(settings.weightOf('c'), TopicWeight.normal);
    expect(settings.toJson(), json);
  });
}
