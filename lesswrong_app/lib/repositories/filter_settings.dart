import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/json.dart';

/// How strongly a topic is favoured in the frontpage feed.
enum TopicWeight {
  hidden('Hidden'),
  reduced('Reduced'),
  normal('Default'),
  boosted('Subscribed'),
  required('Required');

  const TopicWeight(this.wire);

  final String wire;

  /// Reads the site's representation, which also allows numeric karma offsets
  /// and multipliers such as `"x1.5"`.
  static TopicWeight parse(Object? value) {
    for (final weight in values) {
      if (weight.wire == value) return weight;
    }
    if (value is num) {
      if (value > 0) return boosted;
      if (value < 0) return reduced;
    }
    if (value is String && value.startsWith('x')) {
      final factor = double.tryParse(value.substring(1)) ?? 1;
      if (factor > 1) return boosted;
      if (factor < 1) return reduced;
    }
    return normal;
  }
}

class TopicFilter extends Equatable {
  const TopicFilter({
    required this.tagId,
    required this.tagName,
    required this.mode,
  });

  factory TopicFilter.fromJson(Json json) => TopicFilter(
    tagId: json.string('tagId'),
    tagName: json.string('tagName'),
    mode: json['filterMode'],
  );

  final String tagId;
  final String tagName;

  /// The site's own value, kept verbatim so that a setting this app cannot
  /// express survives a round trip.
  final Object? mode;

  TopicWeight get weight => TopicWeight.parse(mode);

  Json toJson() => {'tagId': tagId, 'tagName': tagName, 'filterMode': mode};

  @override
  List<Object?> get props => [tagId, tagName, mode];
}

/// The reader's taste in frontpage topics.
///
/// Stored on the account when signed in and on the device otherwise; the
/// server applies it to the feed either way.
class FilterSettings extends Equatable {
  const FilterSettings({
    this.personalBlogMode = 'Hidden',
    this.topics = const [],
  });

  factory FilterSettings.fromJson(Json json) => FilterSettings(
    personalBlogMode: json['personalBlog'],
    topics: json.objects('tags').map(TopicFilter.fromJson).toList(),
  );

  /// The site's own value, kept verbatim like [TopicFilter.mode].
  final Object? personalBlogMode;
  final List<TopicFilter> topics;

  TopicWeight get personalBlog => TopicWeight.parse(personalBlogMode);

  Json toJson() => {
    'personalBlog': personalBlogMode,
    'tags': [for (final topic in topics) topic.toJson()],
  };

  TopicWeight weightOf(String tagId) =>
      topics.where((topic) => topic.tagId == tagId).firstOrNull?.weight ??
      TopicWeight.normal;

  FilterSettings withPersonalBlog(TopicWeight weight) =>
      FilterSettings(personalBlogMode: weight.wire, topics: topics);

  FilterSettings withTopic(String tagId, String tagName, TopicWeight weight) {
    final updated = TopicFilter(
      tagId: tagId,
      tagName: tagName,
      mode: weight.wire,
    );
    final exists = topics.any((topic) => topic.tagId == tagId);
    return FilterSettings(
      personalBlogMode: personalBlogMode,
      topics: [
        for (final topic in topics)
          if (topic.tagId == tagId) updated else topic,
        if (!exists) updated,
      ],
    );
  }

  FilterSettings withoutTopic(String tagId) => FilterSettings(
    personalBlogMode: personalBlogMode,
    topics: topics.where((topic) => topic.tagId != tagId).toList(),
  );

  @override
  List<Object?> get props => [personalBlogMode, topics];
}
