import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/resource/resource.dart';

/// The post or sequence the site is currently highlighting.
class Spotlight extends Equatable {
  const Spotlight({
    required this.title,
    required this.location,
    this.subtitle = '',
    this.html = '',
    this.imageId,
  });

  static Spotlight? fromJson(Json json) {
    final post = json.object('post');
    final sequence = json.object('sequence');
    final tag = json.object('tag');
    final (title, location) = switch (json.string('documentType')) {
      'Sequence' when sequence != null => (
        sequence.string('title'),
        '/s/${sequence.string('_id')}',
      ),
      'Tag' when tag != null => (
        tag.string('name'),
        '/w/${tag.string('slug')}',
      ),
      _ when post != null => (
        post.string('title'),
        Post(id: post.string('_id'), slug: post.string('slug')).location,
      ),
      _ => ('', ''),
    };
    if (location.isEmpty) return null;
    return Spotlight(
      title: json.stringOrNull('customTitle') ?? title,
      location: location,
      subtitle: json.string('customSubtitle'),
      html: json.object('description')?.string('html') ?? '',
      imageId: json.stringOrNull('spotlightImageId'),
    );
  }

  final String title;
  final String location;
  final String subtitle;
  final String html;
  final String? imageId;

  @override
  List<Object?> get props => [title, location, subtitle, html, imageId];
}

/// A sequence or collection the reader has started.
class ReadingInProgress extends Equatable {
  const ReadingInProgress({
    required this.title,
    required this.nextPost,
    required this.read,
    required this.total,
    this.sequenceId,
    this.imageId,
  });

  final String title;
  final Post nextPost;
  final int read;
  final int total;
  final String? sequenceId;
  final String? imageId;

  String get location => sequenceId == null
      ? nextPost.location
      : '/s/$sequenceId/p/${nextPost.id}';

  @override
  List<Object?> get props => [
    title,
    nextPost,
    read,
    total,
    sequenceId,
    imageId,
  ];
}

/// A post chosen by the community's annual review.
class ReviewWinner extends Equatable {
  const ReviewWinner({
    required this.post,
    required this.year,
    required this.category,
    required this.ranking,
    this.artUrl,
  });

  final Post post;
  final int year;
  final String category;
  final int ranking;
  final String? artUrl;

  @override
  List<Object?> get props => [post, year, category, ranking, artUrl];
}

/// Reads sequences, collections and the annual review's selections.
class LibraryRepository {
  LibraryRepository(this._api, this._cached);

  final LessWrongApi _api;
  final CachedApi _cached;

  /// The site's own books, in the order its library lists them.
  static const collectionSlugs = [
    'rationality',
    'codex',
    'hpmor',
    'highlights',
    'bestoflesswrong',
  ];

  Stream<Snapshot<SequenceDetail>> watchSequence(String id) => _cached
      .watch(
        GraphqlQuery(
          r'''
query Sequence($id: String!) {
  sequence(selector: { _id: $id }) {
    result {
      ...SequenceBrief
      contents { _id html }
      chapters { _id title contents { _id html } posts { ...PostList } }
    }
  }
}''',
          fragments: {...SequenceBrief.fragments, ...Post.listFragments},
          variables: {'id': id},
        ),
      )
      .mapData((data) {
        final sequence = data.object('sequence')?.object('result');
        if (sequence == null) throw const NotFoundException();
        return SequenceDetail.fromJson(sequence);
      });

  /// A collection's table of contents. Posts carry only what the table shows:
  /// Rationality: A-Z alone has over three hundred of them.
  Stream<Snapshot<LibraryCollection>> watchCollection(String slug) async* {
    // The API looks collections up by id only, so find the id first. The card
    // list is almost always cached by the time anyone opens a collection.
    final cards = await watchCollections().first;
    final card = cards.data
        .where((collection) => collection.slug == slug)
        .firstOrNull;
    if (card == null) throw const NotFoundException();

    yield* _cached
        .watch(
          GraphqlQuery(
            r'''
query Collection($id: String!) {
  collection(selector: { _id: $id }) {
    result {
      _id title slug gridImageId postsCount readPostsCount
      contents { _id html }
      books {
        _id title subtitle
        contents { _id html }
        posts { ...PostLink }
        sequences {
          ...SequenceBrief
          chapters { _id title posts { ...PostLink } }
        }
      }
    }
  }
}''',
            fragments: {...SequenceBrief.fragments, _postLinkFragment},
            variables: {'id': card.id},
          ),
        )
        .mapData((data) {
          final collection = data.object('collection')?.object('result');
          if (collection == null) throw const NotFoundException();
          return LibraryCollection.fromJson(collection);
        });
  }

  Stream<Snapshot<List<LibraryCollection>>> watchCollections() => _cached
      .watch(
        GraphqlQuery('''
query CollectionCards {
  collections(limit: 50) {
    results { _id title slug gridImageId postsCount readPostsCount }
  }
}'''),
      )
      .mapData((data) {
        final bySlug = {
          for (final json
              in data.object('collections')?.objects('results') ??
                  const <Json>[])
            json.string('slug'): LibraryCollection.fromJson(json),
        };
        return [for (final slug in collectionSlugs) ?bySlug[slug]];
      });

  Stream<Snapshot<List<SequenceBrief>>> watchCuratedSequences() =>
      _watchSequences(const {'curatedSequences': <String, Object?>{}}, 60);

  Stream<Snapshot<List<SequenceBrief>>> watchCommunitySequences({
    int limit = 25,
  }) => _watchSequences(
    const {'communitySequences': <String, Object?>{}},
    limit,
  );

  Future<List<SequenceBrief>> fetchCommunitySequences({
    required int offset,
    int limit = 25,
  }) async {
    final query = _sequencesQuery(
      const {'communitySequences': <String, Object?>{}},
      limit,
      offset,
    );
    return _readSequences(
      await _api.query(query.document, variables: query.variables),
    );
  }

  Stream<Snapshot<List<SequenceBrief>>> watchSequencesByUser(String userId) =>
      _watchSequences({
        'userProfile': {'userId': userId},
      }, 100);

  Stream<Snapshot<Spotlight?>> watchSpotlight() => _cached
      .watch(
        GraphqlQuery('''
query Spotlight {
  currentSpotlight {
    _id documentType customTitle customSubtitle spotlightImageId
    description { _id html }
    post { _id slug title } sequence { _id title } tag { _id slug name }
  }
}'''),
      )
      .mapData((data) {
        final spotlight = data.object('currentSpotlight');
        return spotlight == null ? null : Spotlight.fromJson(spotlight);
      });

  Stream<Snapshot<List<ReadingInProgress>>> watchContinueReading() => _cached
      .watch(
        GraphqlQuery(
          '''
query ContinueReading {
  ContinueReading {
    numRead numTotal
    sequence { _id title gridImageId }
    collection { _id title gridImageId }
    nextPost { ...PostList }
  }
}''',
          fragments: Post.listFragments,
        ),
      )
      .mapData(
        (data) => [
          for (final json in data.objects('ContinueReading'))
            if (json.object('nextPost') case final post?)
              ReadingInProgress(
                title:
                    json.object('sequence')?.stringOrNull('title') ??
                    json.object('collection')?.string('title') ??
                    '',
                sequenceId: json.object('sequence')?.stringOrNull('_id'),
                imageId:
                    json.object('sequence')?.stringOrNull('gridImageId') ??
                    json.object('collection')?.stringOrNull('gridImageId'),
                nextPost: Post.fromJson(post),
                read: json.integer('numRead'),
                total: json.integer('numTotal'),
              ),
        ],
      );

  /// Moves the reader's bookmark in a sequence along to [postId].
  Future<void> updateContinueReading(String sequenceId, String postId) =>
      _api.mutate(
        r'''
mutation UpdateContinueReading($sequenceId: String!, $postId: String!) {
  updateContinueReading(sequenceId: $sequenceId, postId: $postId)
}''',
        variables: {'sequenceId': sequenceId, 'postId': postId},
      );

  Stream<Snapshot<List<ReviewWinner>>> watchReviewWinners() => _cached
      .watch(
        GraphqlQuery(
          '''
query ReviewWinners {
  GetAllReviewWinners {
    _id title slug isRead
    user { ...UserBrief }
    reviewWinner {
      _id reviewYear category reviewRanking
      reviewWinnerArt { _id splashArtImageUrl }
    }
  }
}''',
          fragments: const {UserBrief.fragment},
        ),
      )
      .mapData(
        (data) => [
          for (final json in data.objects('GetAllReviewWinners'))
            if (json.object('reviewWinner') case final winner?)
              ReviewWinner(
                post: Post.fromJson(json),
                year: winner.integer('reviewYear'),
                category: winner.string('category'),
                ranking: winner.integer('reviewRanking'),
                artUrl: winner
                    .object('reviewWinnerArt')
                    ?.stringOrNull('splashArtImageUrl'),
              ),
        ],
      );

  static const _postLinkFragment = '''
fragment PostLink on Post {
  _id slug title isRead readTimeMinutes user { ...UserBrief }
}
''';

  Stream<Snapshot<List<SequenceBrief>>> _watchSequences(
    Json selector,
    int limit,
  ) => _cached
      .watch(_sequencesQuery(selector, limit, 0))
      .mapData(_readSequences);

  static GraphqlQuery _sequencesQuery(Json selector, int limit, int offset) =>
      GraphqlQuery(
        r'''
query Sequences($selector: SequenceSelector, $limit: Int, $offset: Int) {
  sequences(selector: $selector, limit: $limit, offset: $offset) {
    results { ...SequenceBrief }
  }
}''',
        fragments: SequenceBrief.fragments,
        variables: {'selector': selector, 'limit': limit, 'offset': offset},
      );

  static List<SequenceBrief> _readSequences(Json data) =>
      data
          .object('sequences')
          ?.objects('results')
          .map(SequenceBrief.fromJson)
          .toList() ??
      const [];
}
