import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/resource/resource.dart';

/// Reads tags and their wiki pages.
class TagsRepository {
  TagsRepository(this._api, this._cached);

  final LessWrongApi _api;
  final CachedApi _cached;

  /// The page called [slug]. Lenses have names of their own, by which links
  /// know them, and lead to the page they belong to.
  Stream<Snapshot<WikiPage>> watchPage(String slug) => _cached
      .watch(
        GraphqlQuery(
          '''
query WikiPage(\$slug: String!) {
  tags(selector: { tagBySlug: { slug: \$slug } }, limit: 1) {
    results { ${WikiPage.fields} }
  }
  multiDocuments(selector: { lensBySlug: { slug: \$slug } }, limit: 1) {
    results { _id slug parentTag { ${WikiPage.fields} } }
  }
}''',
          variables: {'slug': slug},
        ),
      )
      .mapData((data) {
        final page = data.object('tags')?.objects('results').firstOrNull;
        if (page != null) return WikiPage.fromJson(page);
        final lens = data
            .object('multiDocuments')
            ?.objects('results')
            .firstOrNull;
        final parent = lens?.object('parentTag');
        if (parent == null) throw const NotFoundException();
        return WikiPage.fromJson(parent, openAt: lens?.stringOrNull('slug'));
      });

  /// The text of one of a page's lenses, as HTML.
  Stream<Snapshot<String>> watchLens(String id) => _cached
      .watch(
        GraphqlQuery(
          r'''
query WikiLens($id: String!) {
  multiDocument(selector: { _id: $id }) {
    result { _id contents { _id html } }
  }
}''',
          variables: {'id': id},
        ),
      )
      .mapData(
        (data) =>
            data
                .object('multiDocument')
                ?.object('result')
                ?.object('contents')
                ?.string('html') ??
            '',
      );

  /// The tags of a post, most fitting first.
  Future<List<PostTag>> fetchOnPost(String postId) async {
    final data = await _api.query(
      '''
query PostTags(\$postId: String!) {
  tagRels(selector: { tagsOnPost: { postId: \$postId } }, limit: 100) {
    results { ${PostTag.fields} }
  }
}''',
      variables: {'postId': postId},
    );
    final results = data.object('tagRels')?.objects('results') ?? const [];
    return [
      for (final json in results)
        // Missing if the user may not see the tag.
        if (json.object('tag') != null) PostTag.fromJson(json),
    ]..sort((a, b) => b.votes.score.compareTo(a.votes.score));
  }

  /// Applies a tag to a post, or votes for it where it already is.
  Future<PostTag> addToPost(String tagId, {required String postId}) async {
    final data = await _api.mutate(
      '''
mutation AddTag(\$tagId: String!, \$postId: String!) {
  addOrUpvoteTag(tagId: \$tagId, postId: \$postId) { ${PostTag.fields} }
}''',
      variables: {'tagId': tagId, 'postId': postId},
    );
    final tag = data.object('addOrUpvoteTag');
    if (tag == null) {
      throw const MalformedResponseException('Nothing returned');
    }
    return PostTag.fromJson(tag);
  }

  /// The site's top-level topics.
  Stream<Snapshot<List<TagBrief>>> watchCore() =>
      _watchList('CoreTags', const {'coreTags': <String, Object?>{}}, 50);

  Stream<Snapshot<List<TagBrief>>> watchAll({int limit = 100}) => _watchList(
    'AllTags',
    const {'allTagsHierarchical': <String, Object?>{}},
    limit,
  );

  Future<List<TagBrief>> fetchAll({
    required int offset,
    int limit = 100,
  }) async {
    final query = _listQuery(
      'AllTags',
      const {'allTagsHierarchical': <String, Object?>{}},
      limit,
      offset,
    );
    return _readList(
      await _api.query(query.document, variables: query.variables),
    );
  }

  Stream<Snapshot<List<TagBrief>>> _watchList(
    String name,
    Json selector,
    int limit,
  ) => _cached.watch(_listQuery(name, selector, limit, 0)).mapData(_readList);

  static GraphqlQuery _listQuery(
    String name,
    Json selector,
    int limit,
    int offset,
  ) => GraphqlQuery(
    '''
query $name(\$selector: TagSelector, \$limit: Int, \$offset: Int) {
  tags(selector: \$selector, limit: \$limit, offset: \$offset) {
    results { _id name slug core postCount }
  }
}''',
    variables: {'selector': selector, 'limit': limit, 'offset': offset},
  );

  static List<TagBrief> _readList(Json data) =>
      data.object('tags')?.objects('results').map(TagBrief.fromJson).toList() ??
      const [];
}
