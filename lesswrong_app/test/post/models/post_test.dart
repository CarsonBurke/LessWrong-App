import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/post/models/models.dart';

void main() {
  group('Post', () {
    test('parses a GraphQL record', () {
      final post = Post.fromJson(const {
        '_id': 'abc',
        'slug': 'my-post',
        'title': 'My post',
        'url': 'https://example.com/original',
        'postedAt': '2026-01-02T03:04:05.000Z',
        'baseScore': 42,
        'voteCount': 7,
        'commentCount': 3,
        'contents': {
          'wordCount': 500,
          'html': '<p>Body</p>',
          'plaintextDescription': 'Body',
        },
        'user': {'displayName': 'Author'},
      });

      expect(post.id, 'abc');
      expect(post.slug, 'my-post');
      expect(post.title, 'My post');
      expect(post.baseScore, 42);
      expect(post.voteCount, 7);
      expect(post.commentCount, 3);
      expect(post.wordCount, 500);
      expect(post.authorName, 'Author');
      expect(post.htmlContent, '<p>Body</p>');
      expect(post.postedAt, DateTime.utc(2026, 1, 2, 3, 4, 5));
    });

    test('falls back to defaults when fields are missing or null', () {
      final post = Post.fromJson(const {'_id': 'abc'});

      expect(post.title, isEmpty);
      expect(post.authorName, isEmpty);
      expect(post.postedAt, isNull);
      expect(post.baseScore, 0);
      expect(post.hasBody, isFalse);
    });

    test('parses a search hit, which carries no body', () {
      final post = Post.fromSearchHit(const {
        'objectID': 'xyz',
        'title': 'Found post',
        'authorDisplayName': 'Searcher',
        'baseScore': 12,
        'commentCount': 4,
      });

      expect(post.id, 'xyz');
      expect(post.title, 'Found post');
      expect(post.authorName, 'Searcher');
      expect(post.baseScore, 12);
      expect(post.commentCount, 4);
      expect(post.hasBody, isFalse);
    });

    test('falls back to _id when a search hit has no objectID', () {
      final post = Post.fromSearchHit(const {'_id': 'fallback'});
      expect(post.id, 'fallback');
    });

    group('permalink', () {
      test('includes the slug when one is known', () {
        const post = Post(id: 'abc', slug: 'my-post');
        expect(
          post.permalink.toString(),
          'https://www.lesswrong.com/posts/abc/my-post',
        );
      });

      test('omits the slug when it is unknown', () {
        const post = Post(id: 'abc');
        expect(
          post.permalink.toString(),
          'https://www.lesswrong.com/posts/abc',
        );
      });
    });

    group('readingTimeMinutes', () {
      test('is null when the word count is unknown', () {
        expect(const Post(id: 'a').readingTimeMinutes, isNull);
      });

      test('rounds to at least one minute for very short posts', () {
        expect(const Post(id: 'a', wordCount: 5).readingTimeMinutes, 1);
      });

      test('rounds to the nearest minute', () {
        expect(const Post(id: 'a', wordCount: 500).readingTimeMinutes, 2);
        expect(const Post(id: 'a', wordCount: 1800).readingTimeMinutes, 7);
      });
    });

    test('supports value equality', () {
      expect(const Post(id: 'a'), const Post(id: 'a'));
      expect(const Post(id: 'a'), isNot(const Post(id: 'b')));
    });
  });

  group('Comment', () {
    test('parses a GraphQL record', () {
      final comment = Comment.fromJson(const {
        '_id': 'c1',
        'postId': 'p1',
        'baseScore': 9,
        'voteCount': 2,
        'postedAt': '2026-01-02T03:04:05.000Z',
        'parentCommentId': 'c0',
        'contents': {'html': '<p>Hi</p>'},
        'user': {'displayName': 'Commenter'},
      });

      expect(comment.id, 'c1');
      expect(comment.postId, 'p1');
      expect(comment.baseScore, 9);
      expect(comment.htmlContent, '<p>Hi</p>');
      expect(comment.authorName, 'Commenter');
      expect(comment.parentCommentId, 'c0');
      expect(comment.isTopLevel, isFalse);
    });

    test('treats a comment without a parent as a thread root', () {
      final comment = Comment.fromJson(const {'_id': 'c1'});
      expect(comment.isTopLevel, isTrue);
    });
  });

  group('Paginated', () {
    test('reports more results while the page is short of the total', () {
      expect(
        const Paginated(items: [1, 2], totalCount: 5).hasMore,
        isTrue,
      );
      expect(
        const Paginated(items: [1, 2], totalCount: 2).hasMore,
        isFalse,
      );
    });

    test('empty has no items and no more results', () {
      const page = Paginated<int>.empty();
      expect(page.items, isEmpty);
      expect(page.hasMore, isFalse);
    });
  });
}
