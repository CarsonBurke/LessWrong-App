import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/navigation/site_links.dart';

void main() {
  const id = 'aBcDeFgHiJkLmNoPq';
  const comment = 'qPoNmLkJiHgFeDcBa';

  final cases = {
    '/': '/home',
    '/posts/$id/a-post': '/posts/$id/a-post',
    '/posts/$id': '/posts/$id',
    '/posts/$id/a-post?commentId=$comment':
        '/posts/$id/a-post?commentId=$comment',
    '/posts/$id/a-post#$comment': '/posts/$id/a-post?commentId=$comment',
    '/posts/$id/a-post#A_heading': '/posts/$id/a-post#A_heading',
    '/posts/$id/a-post#Superintelligence':
        '/posts/$id/a-post#Superintelligence',
    '/posts/$id/a%3Fb%2Fc': '/posts/$id/a%3Fb%2Fc',
    '/users/x%3FcommentId=y': '/users/x%3FcommentId=y',
    '/lw/2k/a_post': '/posts/legacy/2k',
    '/r/discussion/lw/2k/a_post/3x': '/posts/legacy/2k',
    '/posts/$id/a-post/comment/$comment':
        '/posts/$id/a-post?commentId=$comment',
    '/s/$id/p/$comment': '/s/$id/p/$comment',
    '/s/$id': '/s/$id',
    '/g/$id/p/$comment': '/posts/$comment',
    '/events/$id/meetup': '/posts/$id',
    '/groups/$id': '/groups/$id',
    '/users/someone?from=x': '/users/someone',
    '/tag/ai': '/w/ai',
    '/w/ai?l=for-beginners': '/w/ai?lens=for-beginners',
    '/manageSubscriptions': '/settings/subscriptions',
    '/w/ai/discussion': '/w/ai/discussion',
    '/w/ai?commentId=$comment': '/w/ai/discussion?commentId=$comment',
    '/codex/a-chapter': '/posts/by-slug/a-chapter',
    '/hpmor': '/collections/hpmor',
    '/bestoflesswrong?year=2023': '/best',
    '/reviewVoting/2024': '/review/2024',
    '/quickReview/2024': '/review/2024',
    '/reviewVoting': '/review',
    '/inbox?conversation=$id': '/inbox/$id',
    '/notifications': '/inbox',
    '/allPosts?timeframe=daily': '/archive',
    '/recentdiscussion': '/discuss',
    '/editPost?postId=$id': '/compose/post?id=$id',
    '/search?query=a%20b': '/search?query=a+b',
  };
  for (final MapEntry(key: path, value: location) in cases.entries) {
    test('$path opens $location', () {
      expect(
        SiteLinks.resolve(Uri.parse('https://www.lesswrong.com$path')),
        location,
      );
      expect(SiteLinks.resolve(Uri.parse(path)), location);
    });
  }

  test('knows the site from its look-alikes', () {
    bool isSite(String link) => SiteLinks.isSite(Uri.parse(link));
    expect(isSite('https://www.lesswrong.com/reviewVoting/2024'), isTrue);
    expect(isSite('https://www.lesswrong.com@example.com/'), isFalse);
    expect(isSite('http://www.lesswrong.com/'), isFalse);
    expect(isSite('javascript:alert(1)'), isFalse);
    expect(isSite(''), isFalse);
  });

  test('leaves what cannot be read to the browser', () {
    final link = Uri.parse('https://www.lesswrong.com/tag/caf%E9');
    expect(SiteLinks.resolve(link), isNull);
  });

  test('leaves other sites and pages the app lacks to the browser', () {
    for (final link in [
      'https://example.com/posts/$id',
      'https://lesswrong.com.example.com/posts/$id',
      'mailto:someone@example.com',
      'javascript:alert(1)',
      'https://www.lesswrong.com/reviewVoting/2018',
    ]) {
      expect(SiteLinks.resolve(Uri.parse(link)), isNull, reason: link);
    }
  });
}
