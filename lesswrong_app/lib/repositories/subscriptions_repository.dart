import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/resource/resource.dart';

/// What a user can follow. Names are the site's collection and type.
enum SubscriptionKind {
  /// Has somebody's posts and comments in the Following feed, without
  /// notifications.
  userActivity('Users', 'newActivityForFeed'),
  userPosts('Users', 'newPosts'),
  userComments('Users', 'newUserComments'),
  userQuickTakes('Users', 'newShortform'),
  postComments('Posts', 'newComments'),
  commentReplies('Comments', 'newReplies'),
  tagPosts('Tags', 'newTagPosts'),
  sequencePosts('Sequences', 'newSequencePosts'),
  groupEvents('Localgroups', 'newEvents');

  const SubscriptionKind(this.collection, this.type);

  final String collection;
  final String type;

  Subscription to(String documentId) => (kind: this, documentId: documentId);
}

/// News of one kind about one document.
typedef Subscription = ({SubscriptionKind kind, String documentId});

/// Something the user follows, and in which ways.
class Followed extends Equatable {
  const Followed({
    required this.id,
    required this.title,
    required this.location,
    required this.kinds,
  });

  final String id;

  /// Empty if the document is gone.
  final String title;
  final String location;
  final List<SubscriptionKind> kinds;

  @override
  List<Object?> get props => [id, title, location, kinds];
}

/// Manages who and what the user follows.
class SubscriptionsRepository {
  SubscriptionsRepository(this._api, this._cached);

  final LessWrongApi _api;
  final CachedApi _cached;

  static final _id = RegExp(r'^\w+$');

  /// How many to list of each kind.
  static const _limit = 300;

  /// Which of [subscriptions] the user has. One that is missing was never
  /// decided on, and the site's defaults apply.
  Future<Map<Subscription, bool>> fetch(
    Iterable<Subscription> subscriptions, {
    required String userId,
  }) async {
    final ids = {
      for (final subscription in subscriptions) subscription.documentId,
    }.toList();
    final data = await _api.query(
      '''
query Subscriptions(
  \$userId: String!, ${[for (final i in ids.indexed) '\$id${i.$1}: String!'].join(', ')}
) {
  ${[
        for (final (index, _) in ids.indexed) '''
  document$index: subscriptions(
    selector: {
      subscriptionState: { userId: \$userId, documentId: \$id$index }
    }
    limit: 50
  ) {
    results { _id type collectionName state }
  }''',
      ].join('\n')}
}''',
      variables: {
        'userId': userId,
        for (final (index, id) in ids.indexed) 'id$index': id,
      },
    );
    return {
      for (final subscription in subscriptions)
        for (final json
            in data
                    .object('document${ids.indexOf(subscription.documentId)}')
                    ?.objects('results') ??
                const <Json>[])
          if (json.string('type') == subscription.kind.type &&
              json.string('collectionName') == subscription.kind.collection)
            subscription: json.string('state') == 'subscribed',
    };
  }

  Future<void> set(Subscription subscription, {required bool isOn}) =>
      _api.mutate(
        r'''
mutation Subscribe($data: CreateSubscriptionDataInput!) {
  createSubscription(data: $data) { data { _id } }
}''',
        variables: {
          'data': {
            'state': isOn ? 'subscribed' : 'suppressed',
            'documentId': subscription.documentId,
            'collectionName': subscription.kind.collection,
            'type': subscription.kind.type,
          },
        },
      );

  /// Everything the user follows, by collection, latest first.
  Stream<Snapshot<Map<String, List<Followed>>>> watchAll(
    String userId,
  ) async* {
    await for (final snapshot in _cached.watch(_allQuery(userId))) {
      final kinds = <String, Map<String, List<SubscriptionKind>>>{};
      for (final kind in SubscriptionKind.values) {
        for (final json
            in snapshot.data.object(kind.name)?.objects('results') ??
                const <Json>[]) {
          final ofDocument =
              (kinds[kind.collection] ??= {})[json.string(
                    'documentId',
                  )] ??=
                  [];
          if (!ofDocument.contains(kind)) ofDocument.add(kind);
        }
      }
      if (kinds.isEmpty) {
        yield snapshot.map((_) => const {});
        continue;
      }
      final names = _namesQuery({
        for (final MapEntry(:key, :value) in kinds.entries)
          key: value.keys.toList(),
      });
      // A stored list goes with the stored names.
      final data = snapshot.isFresh
          ? await _cached.fetch(names)
          : (await _cached.watch(names).first).data;
      yield snapshot.map(
        (_) => {
          for (final MapEntry(key: collection, :value) in kinds.entries)
            collection: _describe(collection, value, data),
        },
      );
    }
  }

  static GraphqlQuery _allQuery(String userId) => GraphqlQuery(
    '''
query AllSubscriptions(\$userId: String!) {
  ${[
      for (final kind in SubscriptionKind.values) '''
  ${kind.name}: subscriptions(
    selector: {
      subscriptionsOfType: {
        userId: \$userId
        collectionName: "${kind.collection}"
        subscriptionType: "${kind.type}"
      }
    }
    limit: $_limit
  ) {
    results { _id documentId }
  }''',
    ].join('\n')}
}''',
    variables: {'userId': userId},
  );

  /// Looks up what the followed documents are called.
  static GraphqlQuery _namesQuery(Map<String, List<String>> ids) {
    final sequences = ids['Sequences'] ?? const [];
    final groups = ids['Localgroups'] ?? const [];
    return GraphqlQuery(
      '''
query FollowedNames(
  \$users: [String!], \$posts: [String!], \$comments: [String!],
  \$tags: [String!]!, \$limit: Int
) {
  Users: users(
    selector: { usersByUserIds: { userIds: \$users } }, limit: \$limit
  ) { results { _id displayName slug } }
  Posts: posts(
    selector: { default: { exactPostIds: \$posts } }, limit: \$limit
  ) { results { _id title slug } }
  Comments: comments(
    selector: { default: { commentIds: \$comments } }, limit: \$limit
  ) { results { _id user { _id displayName } post { _id title } } }
  Tags: tags(
    selector: { tagsByTagIds: { tagIds: \$tags } }, limit: \$limit
  ) { results { _id name slug } }
  ${[
        // There is no asking for several of these at once, but nobody follows
        // many.
        for (final id in sequences.where(_id.hasMatch)) 'Sequences$id: sequence(selector: { _id: "$id" }) { result { _id title } }',
        for (final id in groups.where(_id.hasMatch)) 'Localgroups$id: localgroup(selector: { _id: "$id" }) { result { _id name } }',
      ].join('\n  ')}
}''',
      variables: {
        'users': ids['Users'] ?? const <String>[],
        'posts': ids['Posts'] ?? const <String>[],
        'comments': ids['Comments'] ?? const <String>[],
        'tags': ids['Tags'] ?? const <String>[],
        'limit': _limit * 4,
      },
    );
  }

  static List<Followed> _describe(
    String collection,
    Map<String, List<SubscriptionKind>> kinds,
    Json names,
  ) {
    final documents = {
      for (final json
          in names.object(collection)?.objects('results') ?? const <Json>[])
        json.string('_id'): json,
    };
    return [
      for (final MapEntry(key: id, value: kinds) in kinds.entries)
        () {
          final json =
              documents[id] ??
              names.object('$collection$id')?.object('result') ??
              const <String, dynamic>{};
          final (title, location) = switch (collection) {
            _ when json.isEmpty => ('', ''),
            'Users' => (
              json.string('displayName'),
              UserBrief.fromJson(json).location,
            ),
            'Posts' => (json.string('title'), Post.fromJson(json).location),
            'Comments' => (
              [
                ?json.object('user')?.stringOrNull('displayName'),
                ?json.object('post')?.stringOrNull('title'),
              ].join(' · '),
              '/comments/$id',
            ),
            'Tags' => (json.string('name'), TagBrief.fromJson(json).location),
            'Sequences' => (json.string('title'), '/s/$id'),
            _ => (json.string('name'), '/groups/$id'),
          };
          return Followed(
            id: id,
            title: title,
            location: location,
            kinds: kinds,
          );
        }(),
    ];
  }
}
