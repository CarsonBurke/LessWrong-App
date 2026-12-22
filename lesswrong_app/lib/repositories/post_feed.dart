import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/json.dart';
import 'package:lesswrong_app/repositories/filter_settings.dart';

enum TopPeriod {
  day(1),
  week(7),
  month(30),
  quarter(91),
  year(365),
  allTime(null);

  const TopPeriod(this.days);

  final int? days;
}

enum PostSort { relevance, magic, top, recent, oldest, recentComments }

/// A list of posts the API can produce, identified by its selector.
class PostFeed extends Equatable {
  const PostFeed(this.selector);

  /// The site's default ranking: karma that decays with age, shaped by the
  /// reader's topic weights.
  PostFeed.frontpage(FilterSettings settings)
    : this({
        'magic': {'filterSettings': settings.toJson()},
      });

  /// Everything, newest first, personal blog posts included.
  const PostFeed.latest()
    : this(const {
        'new': {'view': 'new'},
      });

  const PostFeed.curated() : this(const {'curated': <String, Object?>{}});

  PostFeed.top(TopPeriod period, {DateTime? now})
    : this({
        'top': {
          if (period.days case final days?)
            'after': _day(
              (now ?? DateTime.now()).subtract(Duration(days: days)),
            ),
        },
      });

  PostFeed.byUser(String userId, {PostSort sort = PostSort.recent})
    : this({
        'userPosts': {'userId': userId, 'sortedBy': _sortName(sort)},
      });

  /// Posts about a topic. Its name is needed as well as its id because the
  /// site finds them through the same filters the front page has.
  PostFeed.withTag(
    String tagId,
    String tagName, {
    PostSort sort = PostSort.relevance,
  }) : this({
         'tagRelevance': {
           'tagId': tagId,
           'filterSettings': {
             'tags': [
               {'tagId': tagId, 'tagName': tagName, 'filterMode': 'Required'},
             ],
           },
           // The default order, and not one the API has a name for.
           if (sort != PostSort.relevance) 'sortedBy': _sortName(sort),
         },
       });

  const PostFeed.questions()
    : this(const {'recentQuestionActivity': <String, Object?>{}});

  /// Other posts that link to this one.
  PostFeed.linkingTo(String postId)
    : this({
        'pingbackPosts': {'postId': postId},
      });

  PostFeed.drafts(String userId)
    : this({
        'drafts': {'userId': userId, 'includeShared': true},
      });

  const PostFeed.upcomingEvents()
    : this(const {'upcomingEvents': <String, Object?>{}});

  PostFeed.nearbyEvents({required double latitude, required double longitude})
    : this({
        'nearbyEvents': {'lat': latitude, 'lng': longitude},
      });

  PostFeed.inGroup(String groupId, {bool eventsOnly = false})
    : this({
        if (eventsOnly)
          'upcomingEvents': {'groupId': groupId}
        else
          'nonEventGroupPosts': {'groupId': groupId},
      });

  /// Posts published on one calendar day, best first.
  PostFeed.onDay(DateTime day)
    : this({
        'timeframe': {
          'after': day.toUtc().toIso8601String(),
          'before': DateTime(
            day.year,
            day.month,
            // Not 24 hours later, as some days have more or fewer.
            day.day + 1,
          ).toUtc().toIso8601String(),
          'sortedBy': 'top',
        },
      });

  final Json selector;

  static String _sortName(PostSort sort) => switch (sort) {
    PostSort.relevance || PostSort.magic => 'magic',
    PostSort.top => 'top',
    PostSort.recent => 'new',
    PostSort.oldest => 'old',
    PostSort.recentComments => 'recentComments',
  };

  /// Whole days, so that the request, and with it the cache key, stays the
  /// same all day.
  static String _day(DateTime date) =>
      date.toUtc().toIso8601String().substring(0, 10);

  @override
  List<Object?> get props => [selector];
}
