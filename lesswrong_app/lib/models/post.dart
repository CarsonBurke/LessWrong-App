import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/api_config.dart';
import 'package:lesswrong_app/api/json.dart';
import 'package:lesswrong_app/models/sequence.dart';
import 'package:lesswrong_app/models/tag.dart';
import 'package:lesswrong_app/models/user.dart';
import 'package:lesswrong_app/models/votes.dart';

/// When and where an event post takes place.
class EventInfo extends Equatable {
  const EventInfo({
    this.startTime,
    this.endTime,
    this.localStartTime,
    this.localEndTime,
    this.location = '',
    this.isOnline = false,
    this.latitude,
    this.longitude,
    this.contactInfo = '',
    this.links = const {},
    this.hasRsvps = false,
    this.rsvps = const [],
    this.groupId,
    this.groupName = '',
  });

  factory EventInfo.fromJson(Json json) {
    final geo = json.object('googleLocation')?.object('geometry');
    final position = geo?.object('location');
    final group = json.object('group');
    return EventInfo(
      startTime: json.date('startTime'),
      endTime: json.date('endTime'),
      localStartTime: json.date('localStartTime')?.toUtc(),
      localEndTime: json.date('localEndTime')?.toUtc(),
      location: json.string('location'),
      isOnline: json.boolean('onlineEvent'),
      latitude: position?.doubleOrNull('lat'),
      longitude: position?.doubleOrNull('lng'),
      contactInfo: json.string('contactInfo'),
      links: {
        for (final (label, key) in const [
          ('Join', 'joinEventLink'),
          ('Register', 'eventRegistrationLink'),
          ('Website', 'website'),
          ('Facebook', 'facebookLink'),
          ('Meetup', 'meetupLink'),
        ])
          label: ?json.stringOrNull(key),
      },
      hasRsvps: json.boolean('activateRSVPs'),
      rsvps: [
        for (final rsvp in json.objects('rsvps'))
          (
            name: rsvp.string('name'),
            response: rsvp.string('response'),
            userId: rsvp.stringOrNull('userId'),
          ),
      ],
      groupId: group?.stringOrNull('_id'),
      groupName: group?.string('name') ?? '',
    );
  }

  final DateTime? startTime;
  final DateTime? endTime;

  /// What the clocks say at the event, by the site stored as though that were
  /// in UTC. For events to be at in person, if the site knows their place.
  final DateTime? localStartTime;
  final DateTime? localEndTime;
  final String location;
  final bool isOnline;
  final double? latitude;
  final double? longitude;
  final String contactInfo;
  final Map<String, String> links;
  final bool hasRsvps;
  final List<({String name, String response, String? userId})> rsvps;
  final String? groupId;
  final String groupName;

  /// Whether [start] and [end] are by the clocks at the event. To attend from
  /// afar, one needs one's own.
  bool get isInPlaceTime =>
      !isOnline &&
      localStartTime != null &&
      (endTime == null || localEndTime != null);

  DateTime? get start => isInPlaceTime ? localStartTime : startTime;
  DateTime? get end => isInPlaceTime ? localEndTime : endTime;

  @override
  List<Object?> get props => [
    startTime,
    endTime,
    localStartTime,
    localEndTime,
    location,
    isOnline,
    latitude,
    longitude,
    contactInfo,
    links,
    hasRsvps,
    rsvps,
    groupId,
    groupName,
  ];
}

/// A human or AI recording of a post.
typedef Narration = ({String audioUrl, Duration duration});

/// An entry in a post's glossary.
class GlossaryTerm extends Equatable {
  const GlossaryTerm({
    required this.term,
    required this.definitionHtml,
    this.alternatives = const [],
  });

  factory GlossaryTerm.fromJson(Json json) => GlossaryTerm(
    term: json.string('term'),
    alternatives: json.strings('altTerms'),
    definitionHtml: json.object('contents')?.string('html') ?? '',
  );

  final String term;
  final List<String> alternatives;
  final String definitionHtml;

  @override
  List<Object?> get props => [term, alternatives, definitionHtml];
}

/// What is left of quotations, lists, footnotes, and lines drawn across the
/// page or under headings in the plain text of a post.
final _markup = RegExp(
  r'^\s*(?:>+|[*+-] ) ?|\[\d+\]|([-=*_])\1{3,}',
  multiLine: true,
);
final _whitespace = RegExp(r'\s+');

/// A post as it appears in a list: everything but the body.
class Post extends Equatable {
  const Post({
    required this.id,
    this.slug = '',
    this.title = '',
    this.linkUrl,
    this.postedAt,
    this.author,
    this.coauthors = const [],
    this.votes = const Votes(),
    this.commentCount = 0,
    this.readMinutes,
    this.wordCount,
    this.excerpt = '',
    this.imageUrl,
    this.tags = const [],
    this.isRead = false,
    this.isBookmarked = false,
    this.isCurated = false,
    this.isPersonalBlog = false,
    this.isQuestion = false,
    this.isEvent = false,
    this.isShortform = false,
    this.isDebate = false,
    this.isDraft = false,
    this.commentsLocked = false,
    this.lastVisitedAt,
    this.lastCommentedAt,
    this.narration,
    this.event,
  });

  factory Post.fromJson(Json json) {
    final author = json.object('user');
    final contents = json.object('contents');
    final narration = json.object('narrationRecording');
    final isEvent = json.boolean('isEvent');
    return Post(
      id: json.string('_id'),
      slug: json.string('slug'),
      title: json.string('title'),
      linkUrl: json.stringOrNull('url'),
      postedAt: json.date('postedAt'),
      author: author == null || json.boolean('hideAuthor')
          ? null
          : UserBrief.fromJson(author),
      coauthors: json.objects('coauthors').map(UserBrief.fromJson).toList(),
      votes: Votes.fromJson(json),
      commentCount: json.integer('commentCount'),
      readMinutes: json.integerOrNull('readTimeMinutes'),
      wordCount: json.integerOrNull('wordCount'),
      excerpt:
          contents
              ?.string('plaintextDescription')
              .replaceAll(_markup, '')
              .replaceAll(_whitespace, ' ')
              .trim() ??
          '',
      imageUrl: switch (json
          .object('socialPreviewData')
          ?.stringOrNull('imageUrl')) {
        final url? => ApiConfig.mediaUrl(url),
        null => null,
      },
      tags: json.objects('tags').map(TagBrief.fromJson).toList(),
      isRead: json.boolean('isRead'),
      isBookmarked: json.boolean('isBookmarked'),
      isCurated: json.date('curatedDate') != null,
      isPersonalBlog: json.date('frontpageDate') == null,
      isQuestion: json.boolean('question'),
      isEvent: isEvent,
      isShortform: json.boolean('shortform'),
      isDebate: json.boolean('debate'),
      isDraft: json.boolean('draft'),
      commentsLocked: json.boolean('commentsLocked'),
      lastVisitedAt: json.date('lastVisitedAt'),
      lastCommentedAt: json.date('lastCommentedAt'),
      narration: narration?.stringOrNull('audioUrl') == null
          ? null
          : (
              audioUrl: narration!.string('audioUrl'),
              duration: Duration(milliseconds: narration.integer('durationMs')),
            ),
      event: isEvent ? EventInfo.fromJson(json) : null,
    );
  }

  /// Builds a post from a search index hit, which is a thinner record.
  factory Post.fromSearchHit(Json hit) => Post(
    id: hit.stringOrNull('objectID') ?? hit.string('_id'),
    slug: hit.string('slug'),
    title: hit.string('title'),
    postedAt: hit.date('postedAt'),
    votes: Votes(score: hit.integer('baseScore')),
    commentCount: hit.integer('commentCount'),
    author: hit.stringOrNull('authorDisplayName') == null
        ? null
        : UserBrief(
            id: hit.string('userId'),
            displayName: hit.string('authorDisplayName'),
            slug: hit.string('authorSlug'),
          ),
  );

  /// Rebuilds a list entry from what the reading history keeps.
  Post.remembered({
    required String id,
    required String title,
    required String slug,
    required String authorName,
  }) : this(
         id: id,
         title: title,
         slug: slug,
         isRead: true,
         author: authorName.isEmpty
             ? null
             : UserBrief(id: '', displayName: authorName, slug: ''),
       );

  /// Everything `...PostList` needs in a document.
  static const Set<String> listFragments = {UserBrief.fragment, _listFragment};

  static const _listFragment =
      '''
fragment PostList on Post {
  _id slug title url postedAt commentCount readTimeMinutes wordCount isRead
  isBookmarked curatedDate frontpageDate question isEvent shortform debate draft
  hideAuthor commentsLocked lastVisitedAt lastCommentedAt votingSystem
  ${Votes.fields}
  startTime endTime localStartTime localEndTime location onlineEvent
  user { ...UserBrief }
  coauthors { ...UserBrief }
  tags { _id name slug core }
  contents { _id plaintextDescription }
  socialPreviewData { imageUrl }
  narrationRecording { _id audioUrl durationMs }
}
''';

  final String id;
  final String slug;
  final String title;

  /// For link posts, the external article this post points at.
  final String? linkUrl;
  final DateTime? postedAt;
  final UserBrief? author;
  final List<UserBrief> coauthors;
  final Votes votes;
  final int commentCount;
  final int? readMinutes;
  final int? wordCount;
  final String excerpt;
  final String? imageUrl;
  final List<TagBrief> tags;
  final bool isRead;
  final bool isBookmarked;
  final bool isCurated;
  final bool isPersonalBlog;
  final bool isQuestion;
  final bool isEvent;
  final bool isShortform;
  final bool isDebate;
  final bool isDraft;
  final bool commentsLocked;
  final DateTime? lastVisitedAt;
  final DateTime? lastCommentedAt;
  final Narration? narration;
  final EventInfo? event;

  /// In-app location, identical to the path on lesswrong.com.
  String get location => slug.isEmpty ? '/posts/$id' : '/posts/$id/$slug';

  bool get isLinkPost => linkUrl != null;

  /// Whether anything was said since the reader last opened this post.
  bool get hasNewComments {
    final visited = lastVisitedAt;
    final commented = lastCommentedAt;
    return commentCount > 0 &&
        visited != null &&
        commented != null &&
        commented.isAfter(visited);
  }

  @override
  List<Object?> get props => [
    id,
    slug,
    title,
    linkUrl,
    postedAt,
    author,
    coauthors,
    votes,
    commentCount,
    readMinutes,
    wordCount,
    excerpt,
    imageUrl,
    tags,
    isRead,
    isBookmarked,
    isCurated,
    isPersonalBlog,
    isQuestion,
    isEvent,
    isShortform,
    isDebate,
    isDraft,
    commentsLocked,
    lastVisitedAt,
    lastCommentedAt,
    narration,
    event,
  ];
}

/// A post opened for reading.
class PostDetail extends Equatable {
  const PostDetail({
    required this.post,
    this.html = '',
    this.glossary = const [],
    this.moderationGuidelinesHtml = '',
    this.sequence,
    this.previous,
    this.next,
    this.canEdit = false,
  });

  factory PostDetail.fromJson(Json json) {
    final sequence = json.object('sequence');
    final previous = json.object('prevPost');
    final next = json.object('nextPost');
    return PostDetail(
      post: Post.fromJson(json),
      html: json.object('contents')?.string('html') ?? '',
      glossary: [
        for (final term in json.objects('glossary'))
          if (term.boolean('approved') && !term.boolean('deleted'))
            GlossaryTerm.fromJson(term),
      ],
      moderationGuidelinesHtml:
          json.object('moderationGuidelines')?.string('html') ?? '',
      sequence: sequence == null ? null : SequenceBrief.fromJson(sequence),
      previous: previous == null ? null : Post.fromJson(previous),
      next: next == null ? null : Post.fromJson(next),
      canEdit: json.string('myEditorAccess') == 'edit',
    );
  }

  /// Everything `...PostDetail` needs in a document. Takes a
  /// `$sequenceId: String` variable, so that reading through a sequence yields
  /// that sequence's neighbours.
  static final Set<String> fragments = {
    ...Post.listFragments,
    ...SequenceBrief.fragments,
    _fragment,
  };

  static const _fragment = r'''
fragment PostDetail on Post {
  ...PostList
  contents { _id html }
  glossary { _id term altTerms approved deleted contents { _id html } }
  moderationGuidelines { _id html }
  myEditorAccess
  sequence(sequenceId: $sequenceId) { ...SequenceBrief }
  prevPost(sequenceId: $sequenceId) { _id slug title }
  nextPost(sequenceId: $sequenceId) { _id slug title }
  googleLocation contactInfo joinEventLink eventRegistrationLink website
  facebookLink meetupLink activateRSVPs rsvps
  group { _id name }
}
''';

  PostDetail withoutSequence() => PostDetail(
    post: post,
    html: html,
    glossary: glossary,
    moderationGuidelinesHtml: moderationGuidelinesHtml,
    canEdit: canEdit,
  );

  final Post post;
  final String html;
  final List<GlossaryTerm> glossary;
  final String moderationGuidelinesHtml;
  final SequenceBrief? sequence;
  final Post? previous;
  final Post? next;
  final bool canEdit;

  @override
  List<Object?> get props => [
    post,
    html,
    glossary,
    moderationGuidelinesHtml,
    sequence,
    previous,
    next,
    canEdit,
  ];
}
