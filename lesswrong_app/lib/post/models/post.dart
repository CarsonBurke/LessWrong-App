import 'dart:math' as math;

import 'package:equatable/equatable.dart';

/// A LessWrong post.
///
/// Instances come from two different shapes of API response: the GraphQL
/// endpoint ([Post.fromJson]) and the search index ([Post.fromSearchHit]),
/// which returns a much thinner record.
class Post extends Equatable {
  const Post({
    required this.id,
    this.slug = '',
    this.title = '',
    this.url = '',
    this.postedAt,
    this.baseScore = 0,
    this.voteCount = 0,
    this.commentCount = 0,
    this.wordCount = 0,
    this.authorName = '',
    this.htmlContent = '',
    this.plaintextDescription = '',
  });

  /// Builds a post from a resolved GraphQL `Posts` record.
  factory Post.fromJson(Map<String, dynamic> json) {
    final contents = json['contents'] as Map<String, dynamic>?;
    final user = json['user'] as Map<String, dynamic>?;
    return Post(
      id: json['_id'] as String,
      slug: json['slug'] as String? ?? '',
      title: json['title'] as String? ?? '',
      url: json['url'] as String? ?? '',
      postedAt: DateTime.tryParse(json['postedAt'] as String? ?? ''),
      baseScore: json['baseScore'] as int? ?? 0,
      voteCount: json['voteCount'] as int? ?? 0,
      commentCount: json['commentCount'] as int? ?? 0,
      wordCount: contents?['wordCount'] as int? ?? 0,
      authorName: user?['displayName'] as String? ?? '',
      htmlContent: contents?['html'] as String? ?? '',
      plaintextDescription: contents?['plaintextDescription'] as String? ?? '',
    );
  }

  /// Builds a post from a search index hit.
  ///
  /// Search hits carry no body, so [htmlContent] is empty and the full post
  /// must be fetched before it can be rendered.
  factory Post.fromSearchHit(Map<String, dynamic> hit) {
    return Post(
      id: hit['objectID'] as String? ?? hit['_id'] as String? ?? '',
      slug: hit['slug'] as String? ?? '',
      title: hit['title'] as String? ?? '',
      postedAt: DateTime.tryParse(hit['postedAt'] as String? ?? ''),
      baseScore: hit['baseScore'] as int? ?? 0,
      commentCount: hit['commentCount'] as int? ?? 0,
      authorName: hit['authorDisplayName'] as String? ?? '',
    );
  }

  /// Average adult reading speed, in words per minute.
  static const _wordsPerMinute = 250;

  final String id;
  final String slug;
  final String title;

  /// For link posts, the external article this post points at. Empty for
  /// posts written on LessWrong itself.
  final String url;
  final DateTime? postedAt;
  final int baseScore;
  final int voteCount;
  final int commentCount;
  final int wordCount;
  final String authorName;
  final String htmlContent;
  final String plaintextDescription;

  /// The canonical permalink on lesswrong.com.
  Uri get permalink => Uri.https(
    'www.lesswrong.com',
    slug.isEmpty ? '/posts/$id' : '/posts/$id/$slug',
  );

  /// Rounded reading time in minutes, or `null` when the length is unknown.
  int? get readingTimeMinutes => wordCount <= 0
      ? null
      : math.max(1, (wordCount / _wordsPerMinute).round());

  /// Whether the body is rich enough to render.
  bool get hasBody => htmlContent.trim().isNotEmpty;

  @override
  List<Object?> get props => [
    id,
    slug,
    title,
    url,
    postedAt,
    baseScore,
    voteCount,
    commentCount,
    wordCount,
    authorName,
    htmlContent,
    plaintextDescription,
  ];
}
