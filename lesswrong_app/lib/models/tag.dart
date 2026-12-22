import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/json.dart';
import 'package:lesswrong_app/models/votes.dart';

/// A tag as shown on a chip.
class TagBrief extends Equatable {
  const TagBrief({
    required this.id,
    required this.name,
    required this.slug,
    this.isCore = false,
    this.postCount = 0,
  });

  factory TagBrief.fromJson(Json json) => TagBrief(
    id: json.stringOrNull('_id') ?? json.string('objectID'),
    name: json.string('name'),
    slug: json.string('slug'),
    isCore: json.boolean('core'),
    postCount: json.integer('postCount'),
  );

  final String id;
  final String name;
  final String slug;
  final bool isCore;
  final int postCount;

  String get location => '/w/$slug';

  @override
  List<Object?> get props => [id, name, slug, isCore, postCount];
}

/// A tag as applied to one post. People vote on whether it fits.
class PostTag extends Equatable {
  const PostTag({
    required this.id,
    required this.tag,
    this.votes = const Votes(),
    this.canVote = true,
  });

  factory PostTag.fromJson(Json json) => PostTag(
    id: json.string('_id'),
    tag: TagBrief.fromJson(json.object('tag') ?? const {}),
    votes: Votes.fromJson(json),
    canVote: json.boolean('currentUserCanVote'),
  );

  static const fields =
      '''
_id currentUserCanVote ${Votes.fields}
tag { _id name slug core postCount }
''';

  final String id;
  final TagBrief tag;
  final Votes votes;

  /// Some tags are for the site's moderators to apply.
  final bool canVote;

  @override
  List<Object?> get props => [id, tag, votes, canVote];
}

/// A further article on a wiki page, on the same subject for other readers.
class WikiLens extends Equatable {
  const WikiLens({
    required this.id,
    required this.slug,
    required this.title,
    this.subtitle = '',
  });

  factory WikiLens.fromJson(Json json) => WikiLens(
    id: json.string('_id'),
    slug: json.string('slug'),
    title: json.string('tabTitle'),
    subtitle: json.string('tabSubtitle'),
  );

  final String id;
  final String slug;
  final String title;

  /// Usually whom it is for, and all that tells some lenses apart.
  final String subtitle;

  String get label => [title, if (subtitle.isNotEmpty) subtitle].join(' · ');

  @override
  List<Object?> get props => [id, slug, title, subtitle];
}

/// A wiki page: a tag with its article.
class WikiPage extends Equatable {
  const WikiPage({
    required this.tag,
    this.html = '',
    this.isWikiOnly = false,
    this.parent,
    this.subTags = const [],
    this.lenses = const [],
    this.openAt,
    this.bannerImageId,
  });

  factory WikiPage.fromJson(Json json, {String? openAt}) {
    final parent = json.object('parentTag');
    return WikiPage(
      tag: TagBrief.fromJson(json),
      html: json.object('description')?.string('html') ?? '',
      isWikiOnly: json.boolean('wikiOnly'),
      parent: parent == null ? null : TagBrief.fromJson(parent),
      subTags: json.objects('subTags').map(TagBrief.fromJson).toList(),
      lenses: [
        for (final lens
            in [...json.objects('lenses')]..sort(
              (a, b) => a.integer('index').compareTo(b.integer('index')),
            ))
          if (!lens.boolean('deleted')) WikiLens.fromJson(lens),
      ],
      openAt: openAt,
      bannerImageId: json.stringOrNull('bannerImageId'),
    );
  }

  static const fields = '''
_id name slug core postCount wikiOnly bannerImageId
description { _id html }
parentTag { _id name slug }
subTags { _id name slug postCount }
lenses { _id slug tabTitle tabSubtitle index deleted }
''';

  final TagBrief tag;
  final String html;
  final bool isWikiOnly;
  final TagBrief? parent;
  final List<TagBrief> subTags;
  final List<WikiLens> lenses;

  /// The slug of the lens that was asked for, if the page was found by that.
  final String? openAt;
  final String? bannerImageId;

  @override
  List<Object?> get props => [
    tag,
    html,
    isWikiOnly,
    parent,
    subTags,
    lenses,
    openAt,
    bannerImageId,
  ];
}
