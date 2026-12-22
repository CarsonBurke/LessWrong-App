import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';

enum SearchIndex { posts, comments, tags, users, sequences }

/// Text with the matched terms marked, split into alternating runs.
typedef MarkedText = List<({String text, bool isMatch})>;

/// One search result, reduced to what a result row shows.
class SearchHit extends Equatable {
  const SearchHit({
    required this.index,
    required this.id,
    required this.title,
    required this.location,
    this.snippet = const [],
    this.author = '',
    this.score = 0,
    this.date,
  });

  factory SearchHit.fromJson(SearchIndex index, Json json) {
    final snippets = json.object('_snippetResult') ?? const {};
    String snippet(String field) =>
        snippets.object(field)?.stringOrNull('value') ?? json.string(field);

    switch (index) {
      case SearchIndex.posts:
        final post = Post.fromSearchHit(json);
        return SearchHit(
          index: index,
          id: post.id,
          title: post.title,
          location: post.location,
          snippet: parseMarkedText(snippet('body')),
          author: post.author?.displayName ?? '',
          score: post.votes.score,
          date: post.postedAt,
        );
      case SearchIndex.comments:
        final comment = Comment.fromSearchHit(json);
        return SearchHit(
          index: index,
          id: comment.id,
          title: comment.postTitle,
          location: comment.location,
          snippet: parseMarkedText(snippet('body')),
          author: comment.author?.displayName ?? '',
          score: comment.votes.score,
          date: comment.postedAt,
        );
      case SearchIndex.tags:
        final tag = TagBrief.fromJson(json);
        return SearchHit(
          index: index,
          id: tag.id,
          title: tag.name,
          location: tag.location,
          snippet: parseMarkedText(snippet('description')),
          score: tag.postCount,
        );
      case SearchIndex.users:
        return SearchHit(
          index: index,
          id: json.string('objectID'),
          title: json.string('displayName'),
          location: '/users/${json.string('slug')}',
          snippet: parseMarkedText(snippet('bio')),
          score: json.integer('karma'),
          date: json.date('createdAt'),
        );
      case SearchIndex.sequences:
        final sequence = SequenceBrief.fromJson(json);
        return SearchHit(
          index: index,
          id: sequence.id,
          title: sequence.title,
          location: sequence.location,
          snippet: parseMarkedText(snippet('plaintextDescription')),
          author: json.string('authorDisplayName'),
        );
    }
  }

  final SearchIndex index;
  final String id;
  final String title;
  final String location;
  final MarkedText snippet;
  final String author;

  /// Karma, or the number of posts for a tag.
  final int score;
  final DateTime? date;

  @override
  List<Object?> get props => [
    index,
    id,
    title,
    location,
    snippet,
    author,
    score,
    date,
  ];
}

class SearchResults extends Equatable {
  const SearchResults({this.hits = const [], this.total = 0});

  final List<SearchHit> hits;
  final int total;

  @override
  List<Object?> get props => [hits, total];
}

/// Splits the search engine's `<em>`-marked text into runs.
MarkedText parseMarkedText(String source) {
  final runs = <({String text, bool isMatch})>[];
  var isMatch = false;
  source.splitMapJoin(
    RegExp('</?em>'),
    onMatch: (match) {
      isMatch = match[0] == '<em>';
      return '';
    },
    onNonMatch: (text) {
      final clean = text.replaceAll(RegExp(r'\s+'), ' ');
      if (clean.isNotEmpty) runs.add((text: clean, isMatch: isMatch));
      return '';
    },
  );
  return runs;
}

/// How search results are ordered. Names are the search engine's.
enum SearchSort {
  relevance(''),
  karma('_karma'),
  newest('_newest_first'),
  oldest('_oldest_first');

  const SearchSort(this._suffix);

  final String _suffix;
}

/// Searches everything on the site.
class SearchRepository {
  SearchRepository(this._api);

  final LessWrongApi _api;

  /// Finds [query] in one [index], or across all of them in a single ranking.
  /// Only a single index can be sorted.
  Future<SearchResults> search(
    String query, {
    SearchIndex? index,
    SearchSort sort = SearchSort.relevance,
    int perPage = 20,
    int page = 0,
  }) async {
    final results = await _api.search([
      {
        'indexName': index == null
            ? SearchIndex.values.map((index) => index.name).join(',')
            : '${index.name}${sort._suffix}',
        'params': {'query': query, 'hitsPerPage': perPage, 'page': page},
      },
    ]);
    final result = results.firstOrNull;
    if (result == null) return const SearchResults();
    return SearchResults(
      total: result.integer('nbHits'),
      hits: [
        for (final hit in result.objects('hits'))
          if (index ?? _indexOf(hit) case final index?)
            SearchHit.fromJson(index, hit),
      ],
    );
  }

  /// Which index a hit from a combined search came from. The engine reports
  /// its internal name, such as `posts_1718231`.
  static SearchIndex? _indexOf(Json hit) =>
      SearchIndex.values.asNameMap()[hit.string('_index').split('_').first];
}
