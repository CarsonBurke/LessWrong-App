import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';

/// Kinds of document that can be voted on or bookmarked.
enum DocumentKind {
  post('Post', 'Posts'),
  comment('Comment', 'Comments'),
  message('Message', 'Messages'),
  tag('Tag', 'Tags'),

  /// Whether a tag suits a post.
  tagRel('TagRel', 'TagRels');

  const DocumentKind(this.type, this.collection);

  final String type;
  final String collection;
}

/// Casts votes and keeps bookmarks.
class VotesRepository {
  VotesRepository(this._api);

  final LessWrongApi _api;

  /// Sends the user's whole vote on a document, and returns the resulting
  /// state. The API replaces the previous vote rather than amending it.
  Future<Votes> vote(
    DocumentKind kind,
    String documentId, {
    required VoteStrength vote,
    Json? extendedVote,
  }) async {
    final name = 'performVote${kind.type}';
    final system = kind == DocumentKind.post || kind == DocumentKind.comment
        ? 'votingSystem'
        : '';
    final data = await _api.mutate(
      '''
mutation Vote(\$id: String, \$vote: String, \$extended: JSON) {
  $name(documentId: \$id, voteType: \$vote, extendedVote: \$extended) {
    document { _id $system ${Votes.fields} }
  }
}''',
      variables: {
        'id': documentId,
        'vote': vote.name,
        'extended': extendedVote,
      },
    );
    final document = data.object(name)?.object('document');
    if (document == null) {
      throw const MalformedResponseException('Nothing returned');
    }
    return Votes.fromJson({
      if (kind == DocumentKind.message)
        'votingSystem': 'namesAttachedReactions',
      ...document,
    });
  }

  /// Judges a post in the annual review of [year].
  Future<void> voteInReview(
    String postId,
    ReviewVote vote, {
    required int year,
  }) => _api.mutate(
    r'''
mutation VoteInReview($postId: String, $score: Int, $year: String) {
  submitReviewVote(
    postId: $postId, qualitativeScore: $score, year: $year, dummy: false
  ) { _id }
}''',
    variables: {'postId': postId, 'score': vote.score, 'year': '$year'},
  );

  Future<void> setBookmarked(
    DocumentKind kind,
    String documentId, {
    required bool isBookmarked,
  }) => _api.mutate(
    r'''
mutation SetBookmarked($input: SetIsBookmarkedInput!) {
  setIsBookmarked(input: $input) { data { _id } }
}''',
    variables: {
      'input': {
        'documentId': documentId,
        'collectionName': kind.collection,
        'isBookmarked': isBookmarked,
      },
    },
  );
}
