import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/editable_text.dart';
import 'package:lesswrong_app/repositories/posts_repository.dart'
    show markdownContents;
import 'package:lesswrong_app/resource/resource.dart';

/// A list of comments drawn from across the site.
enum CommentFeed { quickTakes, allQuickTakes, popular, recent }

/// Where a page of the recent discussion feed ended: when its last entry was
/// said, and how many entries came before.
typedef DiscussionCursor = ({String cutoff, int offset});

/// A post, and what was just said about it.
class DiscussionThread {
  const DiscussionThread({
    required this.id,
    required this.post,
    this.comments = const [],
  });

  /// Unlike the post, a thread is in a feed only once.
  final String id;
  final Post post;
  final List<Comment> comments;
}

/// Reads and writes comments, answers and quick takes.
class CommentsRepository {
  CommentsRepository(this._api, this._cached);

  final LessWrongApi _api;
  final CachedApi _cached;

  /// Every comment on a post, flat. Threads run to a few hundred kilobytes at
  /// most, and having all of it means sorting, searching and jumping to new
  /// comments are instant.
  Stream<Snapshot<List<Comment>>> watchForPost(String postId) =>
      _cached.watch(postCommentsQuery(postId)).mapData(_readComments);

  Future<List<Comment>> fetchForPost(String postId) async =>
      _readComments(await _cached.fetch(postCommentsQuery(postId)));

  static GraphqlQuery postCommentsQuery(String postId) => GraphqlQuery(
    r'''
query PostComments($postId: String!) {
  comments(selector: { postCommentsTop: { postId: $postId } }, limit: 2000) {
    results { ...CommentFields }
  }
  answers: comments(
    selector: { answersAndReplies: { postId: $postId } }, limit: 2000
  ) {
    results { ...CommentFields }
  }
}''',
    fragments: Comment.fragments,
    variables: {'postId': postId},
    cacheKey: 'comments/$postId',
  );

  /// Discussion on a wiki page.
  Stream<Snapshot<List<Comment>>> watchForTag(String tagId) => _cached
      .watch(
        GraphqlQuery(
          r'''
query TagComments($tagId: String!) {
  comments(
    selector: { tagDiscussionComments: { tagId: $tagId } }, limit: 500
  ) {
    results { ...CommentFields }
  }
}''',
          fragments: Comment.fragments,
          variables: {'tagId': tagId},
        ),
      )
      .mapData(_readComments);

  Stream<Snapshot<List<Comment>>> watchFeed(
    CommentFeed feed, {
    int limit = 25,
  }) => _cached.watch(_feedQuery(feed, limit, 0)).mapData(_readFeed);

  Future<List<Comment>> fetchFeed(
    CommentFeed feed, {
    int limit = 25,
    int offset = 0,
  }) async {
    // The resolver for popular comments has no offset.
    if (feed == CommentFeed.popular && offset > 0) return const [];
    final query = _feedQuery(feed, limit, offset);
    return _readFeed(
      await _api.query(query.document, variables: query.variables),
    );
  }

  Stream<Snapshot<List<Comment>>> watchByUser(
    String userId, {
    bool quickTakesOnly = false,
    bool topFirst = false,
    int limit = 25,
  }) => _cached
      .watch(_byUserQuery(userId, limit, 0, quickTakesOnly, topFirst))
      .mapData(_readComments);

  Future<List<Comment>> fetchByUser(
    String userId, {
    required int offset,
    bool quickTakesOnly = false,
    bool topFirst = false,
    int limit = 25,
  }) async {
    final query = _byUserQuery(
      userId,
      limit,
      offset,
      quickTakesOnly,
      topFirst,
    );
    return _readComments(
      await _api.query(query.document, variables: query.variables),
    );
  }

  /// A quick take or comment with all its replies.
  Stream<Snapshot<List<Comment>>> watchThread(String rootId) => _cached
      .watch(
        GraphqlQuery(
          r'''
query Thread($id: String!) {
  comments(
    selector: {
      repliesToCommentThreadIncludingRoot: { topLevelCommentId: $id }
    }
    limit: 1000
  ) {
    results { ...CommentWithPost }
  }
}''',
          fragments: Comment.withPostFragments,
          variables: {'id': rootId},
        ),
      )
      .mapData(_readComments);

  Future<Comment> fetchComment(String id) async {
    final data = await _api.query(
      graphqlDocument(r'''
query Comment($id: String!) {
  comment(selector: { _id: $id }) { result { ...CommentWithPost } }
}''', Comment.withPostFragments),
      variables: {'id': id},
    );
    final comment = data.object('comment')?.object('result');
    if (comment == null) throw const NotFoundException();
    return Comment.fromJson(comment);
  }

  Stream<Snapshot<ListPage<DiscussionThread>>> watchRecentDiscussion({
    int limit = 20,
  }) => _cached.watch(_discussionQuery(limit)).mapData(_readDiscussion);

  Future<ListPage<DiscussionThread>> fetchRecentDiscussion(
    DiscussionCursor after, {
    int limit = 20,
  }) async {
    final query = _discussionQuery(limit, after: after);
    return _readDiscussion(
      await _api.query(query.document, variables: query.variables),
    );
  }

  /// What the people the user follows wrote. Needs an account.
  Stream<Snapshot<ListPage<DiscussionThread>>> watchFollowing({
    int limit = 20,
  }) => _cached.watch(_followingQuery(limit)).mapData(_readFollowing);

  Future<ListPage<DiscussionThread>> fetchFollowing(
    DiscussionCursor after, {
    int limit = 20,
  }) async {
    final query = _followingQuery(limit, after: after);
    return _readFollowing(
      await _api.query(query.document, variables: query.variables),
    );
  }

  Stream<Snapshot<List<Comment>>> watchBookmarked() => _cached
      .watch(
        GraphqlQuery('''
query BookmarkedComments {
  bookmarks(selector: { myBookmarkedComments: {} }, limit: 200) {
    results { _id active comment { ...CommentWithPost } }
  }
}''', fragments: Comment.withPostFragments),
      )
      .mapData(
        (data) => [
          for (final bookmark
              in data.object('bookmarks')?.objects('results') ?? const <Json>[])
            if (bookmark.object('comment') case final comment?
                when bookmark.boolean('active'))
              Comment.fromJson(comment),
        ],
      );

  /// Posts a comment and returns it as stored, with the server's HTML.
  Future<Comment> create({
    required String markdown,
    String? postId,
    String? tagId,
    String? parentId,
    bool isAnswer = false,
    bool isQuickTake = false,
    int? reviewYear,
  }) async {
    final data = await _api.mutate(
      graphqlDocument(r'''
mutation CreateComment($data: CreateCommentDataInput!) {
  createComment(data: $data) { data { ...CommentWithPost } }
}''', Comment.withPostFragments),
      variables: {
        'data': {
          'contents': markdownContents(markdown),
          'postId': ?postId,
          if (tagId != null) ...{
            'tagId': tagId,
            'tagCommentType': 'DISCUSSION',
          },
          'parentCommentId': ?parentId,
          if (isAnswer) 'answer': true,
          if (reviewYear != null) 'reviewingForReview': '$reviewYear',
          // Without a post id the server files it under the author's own
          // quick takes, creating that post the first time.
          if (isQuickTake) ...{'shortform': true, 'shortformFrontpage': true},
        },
      },
    );
    return _readMutation(data, 'createComment');
  }

  Future<Comment> edit(String id, String markdown) =>
      _update(id, {'contents': markdownContents(markdown)});

  Future<Comment> setRetracted(String id, {required bool isRetracted}) =>
      _update(id, {'retracted': isRetracted});

  Future<Comment> delete(String id) => _update(id, {'deleted': true});

  Future<EditableText> fetchForEditing(String id) async {
    final data = await _api.query(
      '''
query EditComment(\$id: String!) {
  comment(selector: { _id: \$id }) {
    result { _id contents { ${EditableText.fields} } }
  }
}''',
      variables: {'id': id},
      isAllOrNothing: true,
    );
    final contents = data
        .object('comment')
        ?.object('result')
        ?.object('contents');
    if (contents == null) throw const NotFoundException();
    return EditableText.fromJson(contents);
  }

  Future<void> report({
    required String link,
    required String description,
    String? commentId,
    String? postId,
    bool isSpam = false,
  }) => _api.mutate(
    r'''
mutation Report($data: CreateReportDataInput!) {
  createReport(data: $data) { data { _id } }
}''',
    variables: {
      'data': {
        'link': link,
        'description': description,
        'commentId': ?commentId,
        'postId': ?postId,
        'reportedAsSpam': isSpam,
      },
    },
  );

  Future<Comment> _update(String id, Json changes) async {
    final data = await _api.mutate(
      graphqlDocument(r'''
mutation UpdateComment($id: String!, $data: UpdateCommentDataInput!) {
  updateComment(selector: { _id: $id }, data: $data) {
    data { ...CommentWithPost }
  }
}''', Comment.withPostFragments),
      variables: {'id': id, 'data': changes},
    );
    return _readMutation(data, 'updateComment');
  }

  static Comment _readMutation(Json data, String name) {
    final comment = data.object(name)?.object('data');
    if (comment == null) {
      throw const MalformedResponseException('Nothing returned');
    }
    return Comment.fromJson(comment);
  }

  static GraphqlQuery _byUserQuery(
    String userId,
    int limit,
    int offset,
    bool quickTakesOnly,
    bool topFirst,
  ) => GraphqlQuery(
    r'''
query UserComments($selector: CommentSelector, $limit: Int, $offset: Int) {
  comments(selector: $selector, limit: $limit, offset: $offset) {
    results { ...CommentWithPost }
  }
}''',
    fragments: Comment.withPostFragments,
    variables: {
      'selector': {
        // Among the comments, quick takes come with all replies to them.
        quickTakesOnly ? 'topShortform' : 'profileComments': {
          'userId': userId,
          'sortBy': topFirst ? 'top' : 'new',
        },
      },
      'limit': limit,
      'offset': offset,
    },
  );

  static GraphqlQuery _feedQuery(CommentFeed feed, int limit, int offset) {
    if (feed == CommentFeed.popular) {
      return GraphqlQuery(
        r'''
query PopularComments($limit: Int) {
  PopularComments(limit: $limit) { results { ...CommentWithPost } }
}''',
        fragments: Comment.withPostFragments,
        variables: {'limit': limit},
      );
    }
    return GraphqlQuery(
      r'''
query CommentFeed($selector: CommentSelector, $limit: Int, $offset: Int) {
  comments(selector: $selector, limit: $limit, offset: $offset) {
    results { ...CommentWithPost }
  }
}''',
      fragments: Comment.withPostFragments,
      variables: {
        'selector': switch (feed) {
          CommentFeed.quickTakes => {
            'shortformFrontpage': {'maxAgeDays': 30},
          },
          CommentFeed.allQuickTakes => {
            'topShortform': {'sortBy': 'new'},
          },
          _ => {'allRecentComments': <String, Object?>{}},
        },
        'limit': limit,
        'offset': offset,
      },
    );
  }

  static GraphqlQuery _discussionQuery(
    int limit, {
    DiscussionCursor? after,
  }) => GraphqlQuery(
    r'''
query RecentDiscussion($limit: Int, $cutoff: Date, $offset: Int) {
  RecentDiscussionFeed(limit: $limit, cutoff: $cutoff, offset: $offset) {
    cutoff
    endOffset
    results {
      type
      postCommented {
        ...PostList
        recentComments(commentsLimit: 4) { ...CommentReplying }
      }
      shortformCommented {
        ...PostList
        recentComments(commentsLimit: 4) { ...CommentReplying }
      }
    }
  }
}''',
    fragments: {...Post.listFragments, ...Comment.replyingFragments},
    variables: {
      'limit': limit,
      'cutoff': after?.cutoff,
      'offset': after?.offset ?? 0,
    },
  );

  static ListPage<DiscussionThread> _readDiscussion(Json data) {
    final feed =
        data.object('RecentDiscussionFeed') ?? const <String, dynamic>{};
    final cutoff = feed.stringOrNull('cutoff');
    return ListPage(
      next: cutoff == null
          ? null
          : (cutoff: cutoff, offset: feed.integer('endOffset')),
      [
        for (final entry in feed.objects('results'))
          if (entry.object('postCommented') ??
                  entry.object('shortformCommented')
              case final post?)
            DiscussionThread(
              id: post.string('_id'),
              post: Post.fromJson(post),
              comments: post
                  .objects('recentComments')
                  .map(Comment.fromJson)
                  .toList(),
            ),
      ],
    );
  }

  static GraphqlQuery _followingQuery(int limit, {DiscussionCursor? after}) =>
      GraphqlQuery(
        r'''
query Following($limit: Int, $cutoff: Date, $offset: Int) {
  UltraFeedSubscriptions(limit: $limit, cutoff: $cutoff, offset: $offset) {
    cutoff
    endOffset
    results {
      type
      feedPost { _id post { ...PostList } }
      feedCommentThread {
        _id
        post { ...PostList }
        comments { ...CommentReplying }
      }
    }
  }
}''',
        fragments: {...Post.listFragments, ...Comment.replyingFragments},
        variables: {
          'limit': limit,
          'cutoff': after?.cutoff,
          'offset': after?.offset ?? 0,
        },
      );

  static ListPage<DiscussionThread> _readFollowing(Json data) {
    final feed =
        data.object('UltraFeedSubscriptions') ?? const <String, dynamic>{};
    final cutoff = feed.stringOrNull('cutoff');
    return ListPage(
      next: cutoff == null
          ? null
          : (cutoff: cutoff, offset: feed.integer('endOffset')),
      [
        for (final entry in feed.objects('results'))
          if (entry.object('feedPost') ?? entry.object('feedCommentThread')
              case final thread?)
            // Discussion of wiki pages has no post.
            if (thread.object('post') case final post?)
              DiscussionThread(
                id: thread.string('_id'),
                post: Post.fromJson(post),
                comments: _latest(
                  thread.objects('comments').map(Comment.fromJson).toList(),
                ),
              ),
      ],
    );
  }

  /// The end of a conversation, where the news is.
  static List<Comment> _latest(List<Comment> thread) =>
      thread.length > 3 ? thread.sublist(thread.length - 3) : thread;

  static List<Comment> _readFeed(Json data) =>
      (data.object('comments') ?? data.object('PopularComments'))
          ?.objects('results')
          .map(Comment.fromJson)
          .toList() ??
      const [];

  static List<Comment> _readComments(Json data) {
    // Answers can also appear in the main list; keep each comment once.
    final byId = <String, Comment>{
      for (final list in const ['comments', 'answers'])
        for (final json
            in data.object(list)?.objects('results') ?? const <Json>[])
          json.string('_id'): Comment.fromJson(json),
    };
    return byId.values.toList();
  }
}
