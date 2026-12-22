import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/editable_text.dart';
import 'package:lesswrong_app/repositories/post_feed.dart';
import 'package:lesswrong_app/resource/resource.dart';

/// How far through the recommendations a reader is: the batches they were
/// drawn from, and everything shown so far.
typedef RecommendationCursor = ({
  List<String?> batchIds,
  List<String> shownIds,
});

/// Reads and writes posts.
class PostsRepository {
  PostsRepository(this._api, this._cached);

  final LessWrongApi _api;
  final CachedApi _cached;

  Stream<Snapshot<List<Post>>> watchFeed(PostFeed feed, {int limit = 25}) =>
      _cached.watch(_feedQuery(feed, limit, 0)).mapData(_readFeed);

  Future<List<Post>> fetchFeed(
    PostFeed feed, {
    int limit = 25,
    int offset = 0,
  }) async {
    final query = _feedQuery(feed, limit, offset);
    return _readFeed(
      await _api.query(query.document, variables: query.variables),
    );
  }

  /// The signed-in user's bookmarks, latest first.
  Stream<Snapshot<List<Post>>> watchBookmarked(int limit) =>
      _cached.watch(_bookmarksQuery(limit, 0)).mapData(_readBookmarks);

  Future<List<Post>> fetchBookmarked({
    required int offset,
    required int limit,
  }) async {
    final query = _bookmarksQuery(limit, offset);
    return _readBookmarks(
      await _api.query(query.document, variables: query.variables),
    );
  }

  /// The site's personalised recommendations. Needs an account.
  Stream<Snapshot<ListPage<Post>>> watchRecommended({int limit = 25}) => _cached
      .watch(_recommendedQuery(limit))
      .mapData((data) => _readRecommended(data, null));

  Future<ListPage<Post>> fetchMoreRecommended(
    RecommendationCursor after, {
    int limit = 25,
  }) async {
    final query = _recommendedQuery(limit, after: after);
    return _readRecommended(
      await _api.query(query.document, variables: query.variables),
      after,
    );
  }

  /// A post, as part of the sequence it is being read in, if any.
  Stream<Snapshot<PostDetail>> watchPost(String id, {String? sequenceId}) =>
      _cached.watch(postQuery(id, sequenceId: sequenceId)).map((snapshot) {
        final detail = _readPost(snapshot.data);
        // The stored copy may be from when it was read elsewhere, with other
        // neighbours.
        final isElsewhere =
            !snapshot.isFresh &&
            sequenceId != null &&
            detail.sequence?.id != sequenceId;
        return Snapshot(
          isElsewhere ? detail.withoutSequence() : detail,
          cachedAt: snapshot.cachedAt,
        );
      });

  Future<PostDetail> fetchPost(String id, {String? sequenceId}) async =>
      _readPost(await _cached.fetch(postQuery(id, sequenceId: sequenceId)));

  Future<Post> fetchPostBrief(String id) async {
    final data = await _api.query(
      graphqlDocument(r'''
query PostBrief($id: String!) {
  post(selector: { _id: $id }) { result { ...PostList } }
}''', Post.listFragments),
      variables: {'id': id},
    );
    final post = data.object('post')?.object('result');
    if (post == null) throw const NotFoundException();
    return Post.fromJson(post);
  }

  /// Resolves links to chapters of the site's books, which have no post id.
  Future<Post> fetchPostBySlug(String slug) => _fetchFirst({
    'slugPost': {'slug': slug},
  });

  /// Resolves links from before the site gave posts their present ids.
  Future<Post> fetchPostByLegacyId(String id) => _fetchFirst({
    'legacyIdPost': {'legacyId': id},
  });

  Future<Post> _fetchFirst(Map<String, dynamic> selector) async {
    final posts = await fetchFeed(PostFeed(selector), limit: 1);
    if (posts.isEmpty) throw const NotFoundException();
    return posts.first;
  }

  static GraphqlQuery postQuery(String id, {String? sequenceId}) =>
      GraphqlQuery(
        r'''
query Post($id: String!, $sequenceId: String) {
  post(selector: { _id: $id }) { result { ...PostDetail } }
}''',
        fragments: PostDetail.fragments,
        variables: {'id': id, 'sequenceId': sequenceId},
        cacheKey: 'post/$id',
      );

  Stream<Snapshot<List<Post>>> watchReadHistory({int limit = 50}) => _cached
      .watch(
        GraphqlQuery(
          r'''
query ReadHistory($limit: Int) {
  UserReadHistory(limit: $limit) { posts { ...PostList } }
}''',
          fragments: Post.listFragments,
          variables: {'limit': limit},
        ),
      )
      .mapData(
        (data) =>
            data
                .object('UserReadHistory')
                ?.objects('posts')
                .map(Post.fromJson)
                .toList() ??
            const [],
      );

  Future<void> markRead(String id, {required bool isRead}) => _api.mutate(
    r'''
mutation MarkRead($id: String, $isRead: Boolean) {
  markAsReadOrUnread(postId: $id, isRead: $isRead)
}''',
    variables: {'id': id, 'isRead': isRead},
  );

  /// Tells the site the comments were seen, so that they stop counting as new
  /// in other browsers too.
  Future<void> markCommentsRead(String id) => _api.mutate(
    r'''
mutation CommentsRead($id: String!) {
  markPostCommentsRead(postId: $id)
}''',
    variables: {'id': id},
  );

  Future<void> setHidden(String id, {required bool isHidden}) => _api.mutate(
    r'''
mutation SetHidden($id: String!, $isHidden: Boolean!) {
  setIsHidden(postId: $id, isHidden: $isHidden) { _id }
}''',
    variables: {'id': id, 'isHidden': isHidden},
  );

  /// Creates a post and returns it. Drafts are private to the author.
  Future<Post> create(PostDraft draft) async {
    final data = await _api.mutate(
      graphqlDocument(r'''
mutation CreatePost($data: CreatePostDataInput!) {
  createPost(data: $data) { data { ...PostList } }
}''', Post.listFragments),
      variables: {'data': draft.toJson()},
    );
    return Post.fromJson(_required(data.object('createPost')?.object('data')));
  }

  /// Changes a post that was last known to be as in [from], if it is known.
  Future<Post> update(String id, PostDraft draft, {PostDraft? from}) async {
    // Before anything else, so that a failure means nothing was published.
    if (draft.isOwn && from != null) {
      final kept = draft.tags.map((tag) => tag.id);
      await _withdrawTags(
        id,
        from.tags.map((tag) => tag.id).toSet().difference(kept.toSet()),
      );
    }
    final data = await _api.mutate(
      graphqlDocument(r'''
mutation UpdatePost($id: String!, $data: UpdatePostDataInput!) {
  updatePost(selector: { _id: $id }, data: $data) { data { ...PostList } }
}''', Post.listFragments),
      variables: {
        'id': id,
        'data': draft.toJson(from: from),
      },
    );
    return Post.fromJson(_required(data.object('updatePost')?.object('data')));
  }

  /// Takes back the user's votes for tags on a post.
  ///
  /// The server ought to do so when a post is saved without them, but it can
  /// fail to and keep quiet about it.
  Future<void> _withdrawTags(String postId, Set<String> tagIds) async {
    if (tagIds.isEmpty) return;
    final data = await _api.query(
      r'''
query VotedTags($postId: String!) {
  tagRels(selector: { tagsOnPost: { postId: $postId } }, limit: 100) {
    results { _id tagId currentUserVote }
  }
}''',
      variables: {'postId': postId},
    );
    await Future.wait([
      for (final tagRel
          in data.object('tagRels')?.objects('results') ?? const <Json>[])
        if (tagIds.contains(tagRel.string('tagId')) &&
            VoteStrength.parse(tagRel['currentUserVote']).isUp)
          _api.mutate(
            r'''
mutation WithdrawTag($id: String!) {
  performVoteTagRel(documentId: $id, voteType: "neutral") {
    document { _id }
  }
}''',
            variables: {'id': tagRel.string('_id')},
          ),
    ]);
  }

  Future<void> discardDraft(String id) => _api.mutate(
    r'''
mutation DiscardDraft($id: String!) {
  updatePost(selector: { _id: $id }, data: { deletedDraft: true }) {
    data { _id }
  }
}''',
    variables: {'id': id},
  );

  /// Loads a post for [userId] to edit, as markdown.
  Future<PostDraft> fetchForEditing(String id, {required String userId}) async {
    final data = await _api.query(
      '''
query EditPost(\$id: String!) {
  post(selector: { _id: \$id }) {
    result {
      _id title url draft submitToFrontpage user { _id }
      tags { _id name slug core }
      postCategory
      contents_latest
      latest: contents(version: "draft") { ${EditableText.fields} }
    }
  }
}''',
      variables: {'id': id},
      // Whatever is missing would be replaced by nothing on saving.
      isAllOrNothing: true,
    );
    final post = data.object('post')?.object('result');
    if (post == null) throw const NotFoundException();
    // The site keeps what is typed there as revisions of their own, which are
    // not the text of the post until it is saved.
    final latest = post.object('latest');
    if (latest == null && post.stringOrNull('contents_latest') != null) {
      throw const MalformedResponseException('The post came without its text');
    }
    final text = EditableText.fromJson(latest);
    return PostDraft(
      title: post.string('title'),
      markdown: text.markdown,
      linkUrl: post.stringOrNull('url'),
      isDraft: post.boolean('draft'),
      submitToFrontpage: post['submitToFrontpage'] != false,
      tags: post.objects('tags').map(TagBrief.fromJson).toList(),
      isOwn: post.object('user')?.string('_id') == userId,
      isRichText: text.format != TextFormat.markdown,
      hasPendingText:
          latest != null &&
          latest.string('_id') != post.string('contents_latest'),
      isQuestion: post.string('postCategory') == 'question',
    );
  }

  /// The source of an interactive widget in a post.
  Future<String> fetchWidget(String id) async {
    final data = await _cached.fetch(
      GraphqlQuery(
        r'''
query Widget($id: String!) {
  iframeWidgetSrcdoc(selector: { _id: $id }) { result { _id html } }
}''',
        variables: {'id': id},
      ),
    );
    final html = data
        .object('iframeWidgetSrcdoc')
        ?.object('result')
        ?.stringOrNull('html');
    return html ?? (throw const NotFoundException());
  }

  Stream<Snapshot<PredictionQuestion>> watchPrediction(String questionId) =>
      _cached
          .watch(
            GraphqlQuery(
              '''
query Prediction(\$id: String) {
  ElicitBlockData(questionId: \$id) { ${PredictionQuestion.fields} }
}''',
              variables: {'id': questionId},
            ),
          )
          .mapData(
            (data) => PredictionQuestion.fromJson(
              data.object('ElicitBlockData') ??
                  (throw const NotFoundException()),
            ),
          );

  /// Answers a question with a probability from 1 to 99, or withdraws the
  /// answer.
  Future<PredictionQuestion> predict(String questionId, int? percent) async {
    final data = await _api.mutate(
      '''
mutation Predict(\$id: String, \$percent: Int) {
  MakeElicitPrediction(questionId: \$id, prediction: \$percent) {
    ${PredictionQuestion.fields}
  }
}''',
      variables: {'id': questionId, 'percent': percent},
    );
    return PredictionQuestion.fromJson(
      _required(data.object('MakeElicitPrediction')),
    );
  }

  /// Answers an event invitation. [response] is `yes`, `maybe` or `no`.
  Future<void> rsvp(
    String postId, {
    required String name,
    required String response,
  }) => _api.mutate(
    r'''
mutation Rsvp($postId: String, $name: String, $response: String) {
  RSVPToEvent(postId: $postId, name: $name, response: $response) { _id }
}''',
    variables: {'postId': postId, 'name': name, 'response': response},
  );

  Future<void> cancelRsvp(
    String postId, {
    required String name,
    required String userId,
  }) => _api.mutate(
    r'''
mutation CancelRsvp($postId: String, $name: String, $userId: String) {
  CancelRSVPToEvent(postId: $postId, name: $name, userId: $userId) { _id }
}''',
    variables: {'postId': postId, 'name': name, 'userId': userId},
  );

  static GraphqlQuery _feedQuery(PostFeed feed, int limit, int offset) =>
      GraphqlQuery(
        r'''
query Feed($selector: PostSelector, $limit: Int, $offset: Int) {
  posts(selector: $selector, limit: $limit, offset: $offset) {
    results { ...PostList }
  }
}''',
        fragments: Post.listFragments,
        variables: {
          'selector': feed.selector,
          'limit': limit,
          'offset': offset,
        },
      );

  static List<Post> _readFeed(Json data) =>
      data.object('posts')?.objects('results').map(Post.fromJson).toList() ??
      const [];

  static GraphqlQuery _bookmarksQuery(int limit, int offset) => GraphqlQuery(
    r'''
query BookmarkedPosts($limit: Int, $offset: Int) {
  bookmarks(
    selector: { myBookmarkedPosts: {} }, limit: $limit, offset: $offset
  ) {
    results { _id post { ...PostList } }
  }
}''',
    fragments: Post.listFragments,
    variables: {'limit': limit, 'offset': offset},
  );

  static List<Post> _readBookmarks(Json data) => [
    for (final bookmark
        in data.object('bookmarks')?.objects('results') ?? const <Json>[])
      // Missing if it has been deleted, or made a draft again.
      if (bookmark.object('post') case final post?) Post.fromJson(post),
  ];

  /// The two rankings that are mixed, in the order in which the site expects
  /// their batches to be named when asked for more.
  static const _recommendationScenarios = {
    'configurable': 'recombee-lesswrong-custom',
    'fixed': 'forum-classic',
  };

  static GraphqlQuery _recommendedQuery(
    int limit, {
    RecommendationCursor? after,
  }) => GraphqlQuery(
    r'''
query Recommended($limit: Int, $settings: JSON) {
  RecombeeHybridPosts(limit: $limit, settings: $settings) {
    results { recommId scenario post { ...PostList } }
  }
}''',
    fragments: Post.listFragments,
    variables: {
      'limit': limit,
      'settings': {
        'hybridScenarios': _recommendationScenarios,
        if (after != null) ...{
          'excludedPostIds': after.shownIds,
          'loadMore': {'prevRecommIds': after.batchIds},
        },
      },
    },
  );

  static ListPage<Post> _readRecommended(
    Json data,
    RecommendationCursor? after,
  ) {
    final results =
        data.object('RecombeeHybridPosts')?.objects('results') ??
        const <Json>[];
    final posts = [
      for (final result in results)
        if (result.object('post') case final post?) Post.fromJson(post),
    ];
    if (posts.isEmpty) return const ListPage([]);
    final batches = {
      for (final result in results)
        result.stringOrNull('scenario'): result.stringOrNull('recommId'),
    };
    return ListPage(
      posts,
      next: (
        // Later pages continue the batches of the first.
        batchIds:
            after?.batchIds ??
            [
              for (final scenario in _recommendationScenarios.values)
                batches[scenario],
            ],
        shownIds: [...?after?.shownIds, for (final post in posts) post.id],
      ),
    );
  }

  static PostDetail _readPost(Json data) {
    final post = data.object('post')?.object('result');
    if (post == null) throw const NotFoundException();
    return PostDetail.fromJson(post);
  }
}

/// Unwraps a mutation result the server promised to return.
Json _required(Json? document) =>
    document ?? (throw const MalformedResponseException('Nothing returned'));

/// The editable parts of a post.
class PostDraft extends Equatable {
  const PostDraft({
    this.title = '',
    this.markdown = '',
    this.linkUrl,
    this.isDraft = true,
    this.submitToFrontpage = true,
    this.tags = const [],
    this.isOwn = true,
    this.isRichText = false,
    this.hasPendingText = false,
    this.isQuestion = false,
  });

  /// Reads what [toLocalJson] wrote. The rest is for the site to say, and
  /// comes from [onTopOf].
  factory PostDraft.fromLocalJson(Json json) => PostDraft(
    title: json.string('title'),
    markdown: json.string('markdown'),
    linkUrl: json.stringOrNull('linkUrl'),
    submitToFrontpage: json.boolean('submitToFrontpage'),
    tags: json.objects('tags').map(TagBrief.fromJson).toList(),
  );

  final String title;
  final String markdown;
  final String? linkUrl;
  final bool isDraft;
  final bool submitToFrontpage;
  final List<TagBrief> tags;

  /// Written by the user, rather than shared with them. Only the author may
  /// choose its topics.
  final bool isOwn;

  /// Written in the site's visual editor, which is the only place to edit it:
  /// Markdown has no room for much of what it can contain.
  final bool isRichText;

  /// [markdown] is newer than the text the site would publish.
  final bool hasPendingText;

  final bool isQuestion;

  // What can be changed here, each in a form to compare.
  static String _titleOf(PostDraft draft) => draft.title.trim();
  static String _markdownOf(PostDraft draft) => draft.markdown.trim();
  static String _linkOf(PostDraft draft) => draft.linkUrl?.trim() ?? '';
  static bool _frontpageOf(PostDraft draft) => draft.submitToFrontpage;
  static String _tagsOf(PostDraft draft) =>
      (draft.tags.map((tag) => tag.id).toList()..sort()).join(' ');

  /// The changes from [base] to this, made to the post as [site] has it now.
  /// Without a [base], everything counts as changed.
  PostDraft onTopOf(PostDraft site, {PostDraft? base}) {
    bool isChanged(Object Function(PostDraft draft) part) =>
        base == null || part(this) != part(base);
    return site.copyWith(
      title: isChanged(_titleOf) ? title : null,
      markdown: isChanged(_markdownOf) ? markdown : null,
      linkUrl: isChanged(_linkOf) ? linkUrl ?? '' : null,
      submitToFrontpage: isChanged(_frontpageOf) ? submitToFrontpage : null,
      tags: isChanged(_tagsOf) ? tags : null,
    );
  }

  /// Whether this and [site] both changed the same part of [base], and not to
  /// the same thing.
  bool conflictsWith(PostDraft site, {required PostDraft base}) =>
      const [_titleOf, _markdownOf, _linkOf, _frontpageOf, _tagsOf].any(
        (part) =>
            part(this) != part(base) &&
            part(site) != part(base) &&
            part(this) != part(site),
      );

  PostDraft copyWith({
    String? title,
    String? markdown,
    String? linkUrl,
    bool? isDraft,
    bool? submitToFrontpage,
    List<TagBrief>? tags,
    bool? hasPendingText,
  }) => PostDraft(
    title: title ?? this.title,
    markdown: markdown ?? this.markdown,
    linkUrl: linkUrl ?? this.linkUrl,
    isDraft: isDraft ?? this.isDraft,
    submitToFrontpage: submitToFrontpage ?? this.submitToFrontpage,
    tags: tags ?? this.tags,
    isOwn: isOwn,
    isRichText: isRichText,
    hasPendingText: hasPendingText ?? this.hasPendingText,
    isQuestion: isQuestion,
  );

  bool get _isLinkPost => linkUrl?.trim().isNotEmpty ?? false;

  bool get isBlank =>
      title.trim().isEmpty && markdown.trim().isEmpty && !_isLinkPost;

  /// For keeping unsaved work on the device.
  Json toLocalJson() => {
    'title': title,
    'markdown': markdown,
    'linkUrl': linkUrl,
    'submitToFrontpage': submitToFrontpage,
    'tags': [
      for (final tag in tags)
        {'_id': tag.id, 'name': tag.name, 'slug': tag.slug, 'core': tag.isCore},
    ],
  };

  @override
  List<Object?> get props => [
    title,
    markdown,
    linkUrl ?? '',
    isDraft,
    submitToFrontpage,
    tags,
    isOwn,
    isRichText,
    hasPendingText,
    isQuestion,
  ];

  /// What the API expects, to turn [from] into this.
  Json toJson({PostDraft? from}) => {
    'title': title.trim(),
    // Left out if it is as it was, which spares the formatting of a post
    // written elsewhere, and its history a revision without changes.
    if (from == null || from.hasPendingText || markdown != from.markdown)
      'contents': markdownContents(markdown),
    'url': _isLinkPost ? linkUrl!.trim() : null,
    if (!isQuestion) 'postCategory': _isLinkPost ? 'linkpost' : 'post',
    'draft': isDraft,
    // Never left out: the site would take that for a yes.
    'submitToFrontpage': submitToFrontpage,
    if (isOwn) 'tagRelevance': {for (final tag in tags) tag.id: 1},
  };
}

/// The API's envelope for user-written [markdown].
Json markdownContents(String markdown) => {
  'originalContents': {'type': 'markdown', 'data': markdown},
};
