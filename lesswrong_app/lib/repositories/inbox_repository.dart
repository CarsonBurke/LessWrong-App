import 'package:collection/collection.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/posts_repository.dart'
    show markdownContents;
import 'package:lesswrong_app/resource/resource.dart';

/// Notifications, private messages and karma changes. All of it needs an
/// account.
class InboxRepository {
  InboxRepository(this._api, this._cached);

  final LessWrongApi _api;
  final CachedApi _cached;

  /// How many notifications have come in since the user last looked at them.
  Future<int> fetchUnreadCount() async {
    final data = await _api.query('''
query Unread {
  unreadNotificationCounts { unreadNotifications }
}''');
    return data
            .object('unreadNotificationCounts')
            ?.integer('unreadNotifications') ??
        0;
  }

  Stream<Snapshot<List<AppNotification>>> watchNotifications(
    String userId, {
    int limit = 30,
  }) => _cached
      .watch(_notificationsQuery(userId, limit, 0))
      .mapData(_readNotifications);

  /// The newest notifications, for checking on them in the background, where
  /// there is no cache.
  static Future<List<AppNotification>> fetchLatest(
    LessWrongApi api,
    String userId,
  ) async {
    final query = _notificationsQuery(userId, 20, 0);
    return _readNotifications(
      await api.query(query.document, variables: query.variables),
    );
  }

  Future<List<AppNotification>> fetchNotifications(
    String userId, {
    int limit = 30,
    int offset = 0,
  }) async {
    final query = _notificationsQuery(userId, limit, offset);
    return _readNotifications(
      await _api.query(query.document, variables: query.variables),
    );
  }

  Future<void> markNotificationRead(String id) => _api.mutate(
    r'''
mutation ReadNotification($id: String!) {
  updateNotification(selector: { _id: $id }, data: { viewed: true }) {
    data { _id }
  }
}''',
    variables: {'id': id},
  );

  /// Remembers that the user has looked at everything made up to [time].
  Future<void> markNotificationsSeen(String userId, DateTime time) =>
      _api.mutate(
        r'''
mutation SeeNotifications($userId: String!, $time: Date!) {
  updateUser(
    selector: { _id: $userId }, data: { lastNotificationsCheck: $time }
  ) {
    data { _id }
  }
}''',
        variables: {
          'userId': userId,
          'time': time.toUtc().toIso8601String(),
        },
      );

  Stream<Snapshot<List<Conversation>>> watchConversations(
    String userId, {
    int limit = 30,
  }) => _cached
      .watch(_conversationsQuery(userId, limit, 0))
      .mapData(_readConversations);

  Future<List<Conversation>> fetchConversations(
    String userId, {
    required int offset,
    int limit = 30,
  }) async {
    final query = _conversationsQuery(userId, limit, offset);
    return _readConversations(
      await _api.query(query.document, variables: query.variables),
    );
  }

  /// A conversation with its latest messages, oldest first.
  Stream<Snapshot<({Conversation conversation, List<Message> messages})>>
  watchConversation(String id) => _cached
      .watch(
        GraphqlQuery(
          '''
query Conversation(\$id: String!) {
  conversation(selector: { _id: \$id }) {
    result { ${Conversation.fields} }
  }
  messages(
    selector: { conversationPreview: { conversationId: \$id } }, limit: 500
  ) {
    results { ${Message.fields} }
  }
}''',
          fragments: const {UserBrief.fragment},
          variables: {'id': id},
        ),
      )
      .mapData((data) {
        final conversation = data.object('conversation')?.object('result');
        if (conversation == null) throw const NotFoundException();
        final messages =
            data
                .object('messages')
                ?.objects('results')
                .map(Message.fromJson)
                .toList() ??
            const <Message>[];
        return (
          conversation: Conversation.fromJson(conversation),
          messages: messages.sortedBy(
            (message) => message.createdAt ?? DateTime(0),
          ),
        );
      });

  Future<void> markConversationRead(String id) => _api.mutate(
    r'''
mutation ReadConversation($id: String!) {
  markConversationRead(conversationId: $id)
}''',
    variables: {'id': id},
  );

  Future<Message> sendMessage(String conversationId, String markdown) async {
    final data = await _api.mutate(
      graphqlDocument(
        '''
mutation SendMessage(\$data: CreateMessageDataInput!) {
  createMessage(data: \$data) { data { ${Message.fields} } }
}''',
        const {UserBrief.fragment},
      ),
      variables: {
        'data': {
          'conversationId': conversationId,
          'contents': markdownContents(markdown),
        },
      },
    );
    return Message.fromJson(
      data.requiredObject('createMessage').requiredObject('data'),
    );
  }

  /// Opens the existing conversation with these people, or starts one, and
  /// returns its id.
  Future<String> startConversation(List<String> participantIds) async {
    final data = await _api.mutate(
      r'''
mutation StartConversation($participantIds: [String!]!) {
  initiateConversation(participantIds: $participantIds) { _id }
}''',
      variables: {'participantIds': participantIds},
    );
    return data.requiredObject('initiateConversation').string('_id');
  }

  Future<KarmaReport> fetchKarmaReport() async {
    final data = await _api.query(
      graphqlDocument(
        '''
query KarmaReport {
  currentUser { _id karmaChanges { ${KarmaReport.fields} } }
}''',
        const {KarmaReport.fragments},
      ),
    );
    return KarmaReport.fromJson(
      data.object('currentUser')?.object('karmaChanges') ?? const {},
    );
  }

  Future<void> acknowledgeKarma(KarmaReport report) => _api.mutate(
    r'''
mutation AcknowledgeKarma($start: Date, $end: Date) {
  karmaChangesChecked(startDate: $start, endDate: $end)
}''',
    variables: {'start': report.startDate, 'end': report.endDate},
  );

  static GraphqlQuery _notificationsQuery(
    String userId,
    int limit,
    int offset,
  ) => GraphqlQuery(
    '''
query Notifications(\$userId: String!, \$limit: Int, \$offset: Int) {
  notifications(
    selector: { userNotifications: { userId: \$userId } }
    limit: \$limit
    offset: \$offset
  ) {
    results { ${AppNotification.fields} }
  }
  currentUser { lastNotificationsCheck }
}''',
    variables: {'userId': userId, 'limit': limit, 'offset': offset},
  );

  static List<AppNotification> _readNotifications(Json data) {
    final seenUntil = data
        .object('currentUser')
        ?.date('lastNotificationsCheck');
    return [
      for (final json
          in data.object('notifications')?.objects('results') ?? const <Json>[])
        AppNotification.fromJson(json, seenUntil: seenUntil),
    ];
  }

  static GraphqlQuery _conversationsQuery(
    String userId,
    int limit,
    int offset,
  ) => GraphqlQuery(
    '''
query Conversations(\$userId: String!, \$limit: Int, \$offset: Int) {
  conversations(
    selector: { userConversations: { userId: \$userId } }
    limit: \$limit
    offset: \$offset
  ) {
    results { ${Conversation.fields} }
  }
}''',
    fragments: const {UserBrief.fragment},
    variables: {'userId': userId, 'limit': limit, 'offset': offset},
  );

  static List<Conversation> _readConversations(Json data) =>
      data
          .object('conversations')
          ?.objects('results')
          .map(Conversation.fromJson)
          .toList() ??
      const [];
}
