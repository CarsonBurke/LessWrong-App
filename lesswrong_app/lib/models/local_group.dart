import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/json.dart';
import 'package:lesswrong_app/models/user.dart';

/// A meetup group.
class LocalGroup extends Equatable {
  const LocalGroup({
    required this.id,
    required this.name,
    this.location = '',
    this.isOnline = false,
    this.isInactive = false,
    this.html = '',
    this.contactInfo = '',
    this.links = const {},
    this.organizers = const [],
  });

  factory LocalGroup.fromJson(Json json) => LocalGroup(
    id: json.string('_id'),
    name: json.string('name'),
    location: json.string('location'),
    isOnline: json.boolean('isOnline'),
    isInactive: json.boolean('inactive'),
    html: json.object('contents')?.string('html') ?? '',
    contactInfo: json.string('contactInfo'),
    links: {
      for (final (label, key) in const [
        ('Website', 'website'),
        ('Facebook', 'facebookLink'),
        ('Facebook', 'facebookPageLink'),
        ('Meetup', 'meetupLink'),
        ('Slack', 'slackLink'),
      ])
        label: ?json.stringOrNull(key),
    },
    organizers: json.objects('organizers').map(UserBrief.fromJson).toList(),
  );

  static const briefFields = '_id name location isOnline inactive';

  /// Needs [UserBrief.fragment].
  static const fields =
      '$briefFields contactInfo website facebookLink facebookPageLink '
      'meetupLink slackLink contents { _id html } organizers { ...UserBrief }';

  final String id;
  final String name;
  final String location;
  final bool isOnline;
  final bool isInactive;
  final String html;
  final String contactInfo;
  final Map<String, String> links;
  final List<UserBrief> organizers;

  @override
  List<Object?> get props => [
    id,
    name,
    location,
    isOnline,
    isInactive,
    html,
    contactInfo,
    links,
    organizers,
  ];
}
