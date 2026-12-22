import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/resource/resource.dart';

/// Reads and edits profiles.
class UsersRepository {
  UsersRepository(this._api, this._cached);

  final LessWrongApi _api;
  final CachedApi _cached;

  Stream<Snapshot<UserProfile>> watchProfile(String slug) => _cached
      .watch(
        GraphqlQuery(
          '''
query Profile(\$slug: String!) {
  GetUserBySlug(slug: \$slug) { ${UserProfile.fields} }
}''',
          variables: {'slug': slug},
        ),
      )
      .mapData((data) {
        final user = data.object('GetUserBySlug');
        if (user == null) throw const NotFoundException();
        return UserProfile.fromJson(user);
      });

  /// What the user says about themself, as Markdown.
  Future<({String markdown, bool wasRichText})> fetchBioForEditing(
    String id,
  ) async {
    final data = await _api.query(
      r'''
query EditBio($id: String!) {
  user(selector: { _id: $id }) {
    result { _id biography { _id markdown originalContents { type } } }
  }
}''',
      variables: {'id': id},
    );
    final user = data.object('user')?.object('result');
    if (user == null) throw const NotFoundException();
    // Missing until something has been written.
    final biography = user.object('biography');
    return (
      markdown: biography?.string('markdown') ?? '',
      wasRichText: switch (biography
          ?.object('originalContents')
          ?.string('type')) {
        null || '' || 'markdown' => false,
        _ => true,
      },
    );
  }

  Future<void> updateBio(String id, String markdown) => updateUser(id, {
    'biography': {
      'originalContents': {'type': 'markdown', 'data': markdown},
    },
  });

  /// Resolves a link that names a user by id.
  Future<UserBrief> fetchBrief(String id) async {
    final data = await _api.query(
      graphqlDocument(
        r'''
query UserById($id: String!) {
  user(selector: { _id: $id }) { result { ...UserBrief } }
}''',
        const {UserBrief.fragment},
      ),
      variables: {'id': id},
    );
    final user = data.object('user')?.object('result');
    if (user == null) throw const NotFoundException();
    return UserBrief.fromJson(user);
  }

  /// Changes the signed-in user's own profile or settings.
  Future<void> updateUser(String id, Json changes) => _api.mutate(
    r'''
mutation UpdateUser($id: String!, $data: UpdateUserDataInput!) {
  updateUser(selector: { _id: $id }, data: $data) { data { _id } }
}''',
    variables: {'id': id, 'data': changes},
  );
}
