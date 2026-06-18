import 'dart:convert';

import 'package:http/http.dart' as http;

class LessWrongPost {
  const LessWrongPost({
    required this.id,
    required this.title,
    required this.url,
    required this.postedAt,
    required this.baseScore,
    required this.voteCount,
    required this.commentCount,
    required this.wordCount,
    required this.authorName,
    required this.htmlContent,
    required this.plaintextDescription,
  });

  factory LessWrongPost.fromJson(Map<String, dynamic> json) {
    final contents = json['contents'] as Map<String, dynamic>?;
    final user = json['user'] as Map<String, dynamic>?;
    return LessWrongPost(
      id: json['_id'] as String,
      title: json['title'] as String? ?? '',
      url: json['url'] as String? ?? '',
      postedAt: json['postedAt'] as String? ?? '',
      baseScore: json['baseScore'] as int? ?? 0,
      voteCount: json['voteCount'] as int? ?? 0,
      commentCount: json['commentCount'] as int? ?? 0,
      wordCount: contents?['wordCount'] as int? ?? 0,
      authorName: user?['displayName'] as String? ?? 'Unknown',
      htmlContent: contents?['html'] as String? ?? '',
      plaintextDescription:
          contents?['plaintextDescription'] as String? ?? '',
    );
  }

  final String id;
  final String title;
  final String url;
  final String postedAt;
  final int baseScore;
  final int voteCount;
  final int commentCount;
  final int wordCount;
  final String authorName;
  final String htmlContent;
  final String plaintextDescription;
}

class PostsPage {
  const PostsPage({required this.posts, required this.totalCount});

  final List<LessWrongPost> posts;
  final int totalCount;

  bool get hasMore => posts.length < totalCount;
}

class PostRepository {
  PostRepository({http.Client? client}) : _client = client ?? http.Client();

  static const _endpoint = 'https://www.lesswrong.com/api/streamGraphql';

  static const _singlePostQuery = r'''
query PostsPageWrapper($documentId: String) {
  post(input: {selector: {documentId: $documentId}}, allowNull: true) {
    result {
      _id
      title
      slug
      url
      postedAt
      baseScore
      voteCount
      commentCount
      contents {
        _id
        html
        plaintextDescription
        wordCount
      }
      user {
        _id
        displayName
        slug
      }
    }
  }
}
''';

  static const _multiPostQuery = r'''
query multiPostusePostQuery($selector: PostSelector, $limit: Int, $enableTotal: Boolean, $offset: Int) {
  posts(selector: $selector, limit: $limit, enableTotal: $enableTotal, offset: $offset) {
    results {
      ...PostsList
      __typename
    }
    totalCount
    __typename
  }
}

fragment PostsMinimumInfo on Post {
  _id
  slug
  title
  draft
  shortform
  hideCommentKarma
  af
  userId
  coauthorUserIds
  rejected
  collabEditorDialogue
  __typename
}

fragment PostsBase on Post {
  ...PostsMinimumInfo
  url
  postedAt
  sticky
  metaSticky
  stickyPriority
  status
  frontpageDate
  meta
  deletedDraft
  postCategory
  tagRelevance
  shareWithUsers
  sharingSettings
  linkSharingKey
  contents_latest
  commentCount
  voteCount
  baseScore
  extendedScore
  unlisted
  score
  lastVisitedAt
  isFuture
  isRead
  lastCommentedAt
  lastCommentPromotedAt
  canonicalCollectionSlug
  curatedDate
  commentsLocked
  commentsLockedToAccountsCreatedAfter
  debate
  question
  hiddenRelatedQuestion
  originalPostRelationSourceId
  userId
  location
  googleLocation
  onlineEvent
  globalEvent
  startTime
  endTime
  localStartTime
  localEndTime
  eventRegistrationLink
  joinEventLink
  facebookLink
  meetupLink
  website
  contactInfo
  isEvent
  eventImageId
  eventType
  types
  groupId
  reviewedByUserId
  suggestForCuratedUserIds
  suggestForCuratedUsernames
  reviewForCuratedUserId
  authorIsUnreviewed
  afDate
  suggestForAlignmentUserIds
  reviewForAlignmentUserId
  afBaseScore
  afExtendedScore
  afCommentCount
  afLastCommentedAt
  afSticky
  hideAuthor
  moderationStyle
  ignoreRateLimits
  submitToFrontpage
  shortform
  onlyVisibleToLoggedIn
  onlyVisibleToEstablishedAccounts
  reviewCount
  reviewVoteCount
  positiveReviewVoteCount
  manifoldReviewMarketId
  annualReviewMarketProbability
  annualReviewMarketIsResolved
  annualReviewMarketYear
  annualReviewMarketUrl
  group {
    _id
    name
    organizerIds
    __typename
  }
  rsvpCounts
  podcastEpisodeId
  forceAllowType3Audio
  nominationCount2019
  reviewCount2019
  votingSystem
  disableRecommendation
  __typename
}

fragment UsersMinimumInfo on User {
  _id
  slug
  createdAt
  username
  displayName
  profileImageId
  karma
  afKarma
  deleted
  isAdmin
  htmlBio
  postCount
  commentCount
  sequenceCount
  afPostCount
  afCommentCount
  spamRiskScore
  tagRevisionCount
  reviewedByUserId
  __typename
}

fragment PostsAuthors on Post {
  user {
    ...UsersMinimumInfo
    profileImageId
    moderationStyle
    bannedUserIds
    bannedPersonalUserIds
    moderatorAssistance
    groups
    banned
    allCommentingDisabled
    __typename
  }
  coauthors {
    ...UsersMinimumInfo
    __typename
  }
  __typename
}

fragment TagBasicInfo on Tag {
  _id
  userId
  name
  shortName
  slug
  core
  postCount
  adminOnly
  canEditUserIds
  suggestedAsFilter
  needsReview
  descriptionTruncationCount
  createdAt
  wikiOnly
  deleted
  isSubforum
  noindex
  isArbitalImport
  isPlaceholderPage
  baseScore
  extendedScore
  score
  afBaseScore
  afExtendedScore
  voteCount
  currentUserVote
  currentUserExtendedVote
  __typename
}

fragment TagPreviewFragment on Tag {
  ...TagBasicInfo
  isRead
  parentTag {
    ...TagBasicInfo
    __typename
  }
  subTags {
    ...TagBasicInfo
    __typename
  }
  description {
    _id
    htmlHighlight
    __typename
  }
  canVoteOnRels
  authorOnly
  isArbitalImport
  __typename
}

fragment CommentsList on Comment {
  _id
  postId
  tagId
  tag {
    _id
    slug
    __typename
  }
  relevantTagIds
  relevantTags {
    ...TagPreviewFragment
    __typename
  }
  tagCommentType
  parentCommentId
  topLevelCommentId
  descendentCount
  title
  contents {
    _id
    html
    plaintextMainText
    wordCount
    __typename
  }
  postedAt
  lastEditedAt
  repliesBlockedUntil
  userId
  draft
  deleted
  deletedPublic
  deletedByUserId
  deletedReason
  hideAuthor
  authorIsUnreviewed
  user {
    ...UsersMinimumInfo
    __typename
  }
  currentUserVote
  currentUserExtendedVote
  isBookmarked
  baseScore
  extendedScore
  score
  voteCount
  af
  afDate
  moveToAlignmentUserId
  afBaseScore
  afExtendedScore
  suggestForAlignmentUserIds
  reviewForAlignmentUserId
  needsReview
  answer
  parentAnswerId
  retracted
  postVersion
  reviewedByUserId
  shortform
  shortformFrontpage
  lastSubthreadActivity
  moderatorHat
  hideModeratorHat
  nominatedForReview
  reviewingForReview
  promoted
  promotedByUser {
    ...UsersMinimumInfo
    __typename
  }
  directChildrenCount
  votingSystem
  isPinnedOnProfile
  debateResponse
  rejected
  rejectedReason
  originalDialogueId
  __typename
}

fragment PostsListBase on Post {
  ...PostsBase
  ...PostsAuthors
  readTimeMinutes
  rejectedReason
  customHighlight {
    _id
    html
    plaintextDescription
    __typename
  }
  lastPromotedComment {
    _id
    user {
      ...UsersMinimumInfo
      __typename
    }
    __typename
  }
  bestAnswer {
    ...CommentsList
    __typename
  }
  tags {
    ...TagBasicInfo
    __typename
  }
  socialPreviewData {
    _id
    imageUrl
    __typename
  }
  feedId
  totalDialogueResponseCount
  unreadDebateResponseCount
  dialogTooltipPreview
  disableSidenotes
  __typename
}

fragment PostsList on Post {
  ...PostsListBase
  deletedDraft
  contents {
    _id
    htmlHighlight
    plaintextDescription
    wordCount
    version
    __typename
  }
  isBookmarked
  fmCrosspost {
    isCrosspost
    hostedHere
    foreignPostId
    __typename
  }
  bannedUserIds
  __typename
}
''';

  static const _headers = {
    'Accept': 'application/json',
    'Content-Type': 'application/json; charset=utf-8',
    'Origin': 'https://www.lesswrong.com',
    'Referer': 'https://www.lesswrong.com/',
  };

  final http.Client _client;

  Map<String, dynamic> _resolveRefs(
    Map<String, dynamic> obj,
    Map<String, dynamic> storeDelta,
  ) {
    final resolved = <String, dynamic>{};
    for (final entry in obj.entries) {
      final value = entry.value;
      if (value is Map<String, dynamic> && value.containsKey(r'$ref')) {
        final ref = value[r'$ref'] as String;
        final refData = storeDelta[ref];
        if (refData is Map<String, dynamic>) {
          resolved[entry.key] = _resolveRefs(refData, storeDelta);
        } else {
          resolved[entry.key] = value;
        }
      } else if (value is Map<String, dynamic>) {
        resolved[entry.key] = _resolveRefs(value, storeDelta);
      } else if (value is List) {
        resolved[entry.key] = value.map((item) {
          if (item is Map<String, dynamic>) {
            if (item.containsKey(r'$ref')) {
              final ref = item[r'$ref'] as String;
              final refData = storeDelta[ref];
              if (refData is Map<String, dynamic>) {
                return _resolveRefs(refData, storeDelta);
              }
              return item;
            }
            return _resolveRefs(item, storeDelta);
          }
          return item;
        }).toList();
      } else {
        resolved[entry.key] = value;
      }
    }
    return resolved;
  }

  Future<PostsPage> fetchPosts({required int limit, int offset = 0}) async {
    final payload = jsonEncode([
      {
        'operationName': 'multiPostusePostQuery',
        'variables': {
          'selector': <String, dynamic>{},
          'limit': limit,
          'offset': offset,
          'enableTotal': true,
        },
        'query': _multiPostQuery,
      },
    ]);

    final response = await _client.post(
      Uri.parse(_endpoint),
      headers: {
        ..._headers,
        'x-apollo-operation-name': 'multiPostusePostQuery',
      },
      body: payload,
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to fetch posts: HTTP ${response.statusCode}');
    }

    final body = jsonDecode(response.body) as List<dynamic>;
    final envelope = body[0] as Map<String, dynamic>;
    final storeDelta =
        envelope['storeDelta'] as Map<String, dynamic>? ?? {};

    final resultData = (envelope['result'] as Map<String, dynamic>)['data']
        as Map<String, dynamic>;
    final postsData = resultData['posts'] as Map<String, dynamic>;
    final totalCount = postsData['totalCount'] as int? ?? 0;
    final results = postsData['results'] as List<dynamic>;

    final posts = results.map((item) {
      var postMap = item as Map<String, dynamic>;
      if (postMap.containsKey(r'$ref')) {
        final ref = postMap[r'$ref'] as String;
        postMap = storeDelta[ref] as Map<String, dynamic>? ?? postMap;
      }
      final resolved = _resolveRefs(postMap, storeDelta);
      return LessWrongPost.fromJson(resolved);
    }).toList();

    return PostsPage(posts: posts, totalCount: totalCount);
  }

  Future<LessWrongPost> fetchPost(String postId) async {
    final payload = jsonEncode([
      {
        'operationName': 'PostsPageWrapper',
        'variables': {'documentId': postId},
        'query': _singlePostQuery,
      },
    ]);

    final response = await _client.post(
      Uri.parse(_endpoint),
      headers: {
        ..._headers,
        'Referer': 'https://www.lesswrong.com/posts/$postId',
        'request-origin-path': '/posts/$postId',
        'x-apollo-operation-name': 'PostsPageWrapper',
      },
      body: payload,
    );

    if (response.statusCode != 200) {
      throw Exception('Failed to fetch post: HTTP ${response.statusCode}');
    }

    final body = jsonDecode(response.body) as List<dynamic>;
    final envelope = body[0] as Map<String, dynamic>;
    final storeDelta =
        envelope['storeDelta'] as Map<String, dynamic>? ?? {};

    final resultData = (envelope['result'] as Map<String, dynamic>)['data']
        as Map<String, dynamic>;
    final postResult = (resultData['post'] as Map<String, dynamic>)['result']
        as Map<String, dynamic>;
    final ref = postResult[r'$ref'] as String;

    final postData = storeDelta[ref] as Map<String, dynamic>? ?? {};
    final resolved = _resolveRefs(postData, storeDelta);

    return LessWrongPost.fromJson(resolved);
  }
}
