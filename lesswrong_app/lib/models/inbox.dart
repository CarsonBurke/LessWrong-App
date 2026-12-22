import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/json.dart';
import 'package:lesswrong_app/models/user.dart';
import 'package:lesswrong_app/models/votes.dart';

/// A notification from the site's bell menu.
class AppNotification extends Equatable {
  const AppNotification({
    required this.id,
    required this.type,
    this.message = '',
    this.link,
    this.createdAt,
    this.isRead = false,
    this.documentId,
    this.documentType,
  });

  /// Everything up to [seenUntil] counts as read, whether or not it was
  /// opened.
  factory AppNotification.fromJson(Json json, {DateTime? seenUntil}) {
    final createdAt = json.date('createdAt');
    return AppNotification(
      id: json.string('_id'),
      type: json.string('type'),
      message: json.string('message'),
      link: json.stringOrNull('link'),
      createdAt: createdAt,
      isRead:
          json.boolean('viewed') ||
          (createdAt != null &&
              seenUntil != null &&
              !createdAt.isAfter(seenUntil)),
      documentId: json.stringOrNull('documentId'),
      documentType: json.stringOrNull('documentType'),
    );
  }

  static const fields =
      '_id type message link createdAt viewed documentId documentType';

  final String id;
  final String type;
  final String message;
  final String? link;
  final DateTime? createdAt;
  final bool isRead;
  final String? documentId;
  final String? documentType;

  AppNotification markedRead() => AppNotification(
    id: id,
    type: type,
    message: message,
    link: link,
    createdAt: createdAt,
    isRead: true,
    documentId: documentId,
    documentType: documentType,
  );

  @override
  List<Object?> get props => [
    id,
    type,
    message,
    link,
    createdAt,
    isRead,
    documentId,
    documentType,
  ];
}

/// A private conversation.
class Conversation extends Equatable {
  const Conversation({
    required this.id,
    this.title = '',
    this.participants = const [],
    this.latestActivity,
    this.preview = '',
    this.hasUnread = false,
    this.isModerator = false,
  });

  factory Conversation.fromJson(Json json) => Conversation(
    id: json.string('_id'),
    title: json.string('title'),
    participants: json.objects('participants').map(UserBrief.fromJson).toList(),
    latestActivity: json.date('latestActivity'),
    preview:
        json
            .object('latestMessage')
            ?.object('contents')
            ?.string('plaintextMainText')
            .trim() ??
        '',
    hasUnread: json.boolean('hasUnreadMessages'),
    isModerator: json.boolean('moderator'),
  );

  static const fields = '''
_id title latestActivity hasUnreadMessages moderator
participants { ...UserBrief }
latestMessage { _id contents { _id plaintextMainText(maxLength: 160) } }
''';

  final String id;
  final String title;
  final List<UserBrief> participants;
  final DateTime? latestActivity;
  final String preview;
  final bool hasUnread;
  final bool isModerator;

  /// What to call this conversation from [userId]'s point of view.
  String titleFor(String userId) {
    if (title.isNotEmpty) return title;
    final others = participants.where((user) => user.id != userId);
    return (others.isEmpty ? participants : others)
        .map((user) => user.displayName)
        .join(', ');
  }

  String get location => '/inbox/$id';

  @override
  List<Object?> get props => [
    id,
    title,
    participants,
    latestActivity,
    preview,
    hasUnread,
    isModerator,
  ];
}

/// One message in a [Conversation].
class Message extends Equatable {
  const Message({
    required this.id,
    this.author,
    this.html = '',
    this.createdAt,
    this.votes = const Votes(),
  });

  factory Message.fromJson(Json json) {
    final author = json.object('user');
    return Message(
      id: json.string('_id'),
      author: author == null ? null : UserBrief.fromJson(author),
      html: json.object('contents')?.string('html') ?? '',
      createdAt: json.date('createdAt'),
      votes: Votes.fromJson({
        ...json,
        'votingSystem': 'namesAttachedReactions',
      }),
    );
  }

  static const fields =
      '_id createdAt user { ...UserBrief } contents { _id html } '
      '${Votes.fields}';

  final String id;
  final UserBrief? author;
  final String html;
  final DateTime? createdAt;
  final Votes votes;

  @override
  List<Object?> get props => [id, author, html, createdAt, votes];
}

/// One document whose karma moved.
class KarmaChange extends Equatable {
  const KarmaChange({
    required this.title,
    required this.change,
    required this.location,
    this.about,
    this.isComment = false,
    this.reactions = const [],
  });

  factory KarmaChange.fromJson(Json json, {required bool isComment}) {
    final postId = json.stringOrNull('postId');
    final slug = json.stringOrNull('postSlug') ?? json.string('slug');
    final tagSlug = json.stringOrNull('tagSlug');
    final commentId = json.stringOrNull('commentId') ?? json.string('_id');
    final base = postId != null
        ? '/posts/$postId/$slug'
        : tagSlug != null
        ? '/w/$tagSlug'
        : null;
    final excerpt = _excerptOf(json.stringOrNull('description') ?? '');
    final about =
        json.stringOrNull('postTitle') ?? json.stringOrNull('tagName');
    return KarmaChange(
      title: excerpt.isNotEmpty
          ? excerpt
          : json.stringOrNull('title') ?? about ?? '',
      about: excerpt.isEmpty ? null : about,
      change: json.integer('scoreChange'),
      location: base == null || !isComment
          ? base
          : '$base?commentId=$commentId',
      isComment: isComment,
      reactions: [
        for (final react in json.objects('addedReacts'))
          react.string('reactionType'),
      ],
    );
  }

  /// The site sends the beginning of a comment as the lines of a plain text
  /// message, with quotations and addresses marked up.
  static String _excerptOf(String text) => text
      .replaceAll(RegExp(r'^\s*(?:> ?)+', multiLine: true), '')
      .replaceAll(RegExp(r'\s*\[(?:https?://|/|#)[^\]\s]*(?:\]|$)'), '')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// The title of a post, or how a comment begins.
  final String title;

  /// What a comment is on.
  final String? about;
  final int change;
  final String? location;
  final bool isComment;
  final List<String> reactions;

  @override
  List<Object?> get props => [
    title,
    about,
    change,
    location,
    isComment,
    reactions,
  ];
}

/// A batch of karma movement, as shown by the site's star menu.
class KarmaReport extends Equatable {
  const KarmaReport({
    this.total = 0,
    this.latest = const [],
    this.today = const [],
    this.thisWeek = const [],
    this.startDate,
    this.endDate,
    this.nextUpdate,
  });

  factory KarmaReport.fromJson(Json json) => KarmaReport(
    total: json.integer('totalChange'),
    latest: _changes(json),
    today: _changes(json.object('todaysKarmaChanges')),
    thisWeek: _changes(json.object('thisWeeksKarmaChanges')),
    startDate: json['startDate'] as String?,
    endDate: json['endDate'] as String?,
    nextUpdate: json.date('nextBatchDate'),
  );

  static List<KarmaChange> _changes(Json? json) => [
    ...?json
        ?.objects('posts')
        .map((change) => KarmaChange.fromJson(change, isComment: false)),
    ...?json
        ?.objects('comments')
        .map((change) => KarmaChange.fromJson(change, isComment: true)),
  ]..sort((a, b) => b.change.abs().compareTo(a.change.abs()));

  static const fields = '''
totalChange startDate endDate nextBatchDate
posts { ...PostChange } comments { ...CommentChange }
todaysKarmaChanges {
  posts { ...PostChange } comments { ...CommentChange }
}
thisWeeksKarmaChanges {
  posts { ...PostChange } comments { ...CommentChange }
}
''';

  static const fragments = '''
fragment PostChange on PostKarmaChange {
  _id scoreChange postId title slug addedReacts { reactionType userId }
}
fragment CommentChange on CommentKarmaChange {
  _id scoreChange commentId description postId postTitle postSlug tagSlug
  tagName addedReacts { reactionType userId }
}
''';

  final int total;
  final List<KarmaChange> latest;
  final List<KarmaChange> today;
  final List<KarmaChange> thisWeek;

  /// Bounds of [latest], echoed back verbatim to acknowledge it.
  final String? startDate;
  final String? endDate;

  /// When votes since then will be reported, unless that is at once.
  final DateTime? nextUpdate;

  @override
  List<Object?> get props => [
    total,
    latest,
    today,
    thisWeek,
    startDate,
    endDate,
    nextUpdate,
  ];
}
