import 'dart:math' as math;

import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/json.dart';

/// The parts of a user every byline needs.
class UserBrief extends Equatable {
  const UserBrief({
    required this.id,
    required this.displayName,
    required this.slug,
    this.karma = 0,
  });

  factory UserBrief.fromJson(Json json) => UserBrief(
    id: json.string('_id'),
    displayName: json.string('displayName'),
    slug: json.string('slug'),
    karma: json.integer('karma'),
  );

  static const fragment = '''
fragment UserBrief on User { _id displayName slug karma }
''';

  final String id;
  final String displayName;
  final String slug;
  final int karma;

  String get location => '/users/$slug';

  @override
  List<Object?> get props => [id, displayName, slug, karma];
}

/// A full public profile.
class UserProfile extends Equatable {
  const UserProfile({
    required this.brief,
    this.bioHtml = '',
    this.jobTitle = '',
    this.organization = '',
    this.location = '',
    this.website = '',
    this.links = const {},
    this.createdAt,
    this.afKarma = 0,
    this.postCount = 0,
    this.commentCount = 0,
    this.sequenceCount = 0,
    this.wikiEditCount = 0,
    this.shortformFeedId,
    this.isBanned = false,
    this.isDeleted = false,
  });

  factory UserProfile.fromJson(Json json) {
    final banned = json.date('banned');
    final shortformFeedId = json.stringOrNull('shortformFeedId');
    return UserProfile(
      brief: UserBrief.fromJson(json),
      bioHtml:
          json.object('biography')?.stringOrNull('html') ??
          json.string('htmlBio'),
      jobTitle: json.string('jobTitle'),
      organization: json.string('organization'),
      location: json.string('location'),
      website: json.string('website'),
      links: {
        for (final (label, key) in const [
          ('X', 'twitterProfileURL'),
          ('Bluesky', 'blueskyProfileURL'),
          ('GitHub', 'githubProfileURL'),
          ('LinkedIn', 'linkedinProfileURL'),
          ('Facebook', 'facebookProfileURL'),
        ])
          label: ?json.stringOrNull(key),
      },
      createdAt: json.date('createdAt'),
      afKarma: json.integer('afKarma'),
      // The site counts the post that holds their quick takes.
      postCount: math.max(
        0,
        json.integer('postCount') - (shortformFeedId == null ? 0 : 1),
      ),
      commentCount: json.integer('commentCount'),
      sequenceCount: json.integer('sequenceCount'),
      wikiEditCount: json.integer('tagRevisionCount'),
      shortformFeedId: shortformFeedId,
      isBanned: banned != null && banned.isAfter(DateTime.now()),
      isDeleted: json.boolean('deleted'),
    );
  }

  static const fields = '''
_id displayName slug karma afKarma createdAt jobTitle organization website
location htmlBio biography { _id html } postCount commentCount sequenceCount
tagRevisionCount shortformFeedId banned deleted twitterProfileURL
blueskyProfileURL githubProfileURL linkedinProfileURL facebookProfileURL
''';

  final UserBrief brief;
  final String bioHtml;
  final String jobTitle;
  final String organization;
  final String location;
  final String website;
  final Map<String, String> links;
  final DateTime? createdAt;
  final int afKarma;
  final int postCount;
  final int commentCount;
  final int sequenceCount;
  final int wikiEditCount;
  final String? shortformFeedId;
  final bool isBanned;
  final bool isDeleted;

  @override
  List<Object?> get props => [
    brief,
    bioHtml,
    jobTitle,
    organization,
    location,
    website,
    links,
    createdAt,
    afKarma,
    postCount,
    commentCount,
    sequenceCount,
    wikiEditCount,
    shortformFeedId,
    isBanned,
    isDeleted,
  ];
}
