import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/json.dart';
import 'package:lesswrong_app/models/user.dart';

/// The signed-in user, with the account settings the app acts on.
class CurrentUser extends Equatable {
  const CurrentUser({required this.brief, required this._json});

  factory CurrentUser.fromJson(Json json) =>
      CurrentUser(brief: UserBrief.fromJson(json), json: json);

  static const fields = '''
_id displayName slug karma createdAt email isAdmin shortformFeedId
frontpageFilterSettings votingDisabled acceptedTos
hiddenPostsMetadata { postId }
karmaChangeNotifierSettings
notificationCommentsOnSubscribedPost notificationRepliesToMyComments
notificationSubscribedUserPost notificationSubscribedUserComment
notificationSubscribedTagPost notificationSubscribedSequencePost
notificationShortformContent notificationPrivateMessage
notificationNewMention notificationEventInRadius
auto_subscribe_to_my_posts auto_subscribe_to_my_comments
emailSubscribedToCurated
''';

  final UserBrief brief;

  /// The raw account document. Kept whole so that it can be stored and
  /// restored, and so that settings round-trip unchanged.
  final Json _json;

  String get id => brief.id;
  String get displayName => brief.displayName;
  int get karma => brief.karma;

  /// When the account was made.
  DateTime? get joinedAt => _json.date('createdAt');
  String get email => _json.string('email');
  String? get shortformFeedId => _json.stringOrNull('shortformFeedId');
  bool get votingDisabled => _json.boolean('votingDisabled');
  Json? get filterSettings => _json.object('frontpageFilterSettings');

  Set<String> get hiddenPostIds => {
    for (final entry in _json.objects('hiddenPostsMetadata'))
      entry.string('postId'),
  };

  /// Any other account setting, by its API name.
  Object? setting(String name) => _json[name];

  CurrentUser withSettings(Json changes) =>
      CurrentUser.fromJson({..._json, ...changes});

  Json toJson() => _json;

  @override
  List<Object?> get props => [brief, _json];
}
