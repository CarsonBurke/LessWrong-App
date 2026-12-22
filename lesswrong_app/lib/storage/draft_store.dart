import 'package:equatable/equatable.dart';
import 'package:sqflite/sqflite.dart';

/// Identifies what an unfinished piece of writing is for.
extension type const DraftKey._(String value) {
  const DraftKey.reply({required String? postId, String? parentId})
    : this._('reply/$postId/$parentId');
  const DraftKey.topic(String tagId) : this._('topic/$tagId');
  const DraftKey.edit(String documentId) : this._('edit/$documentId');
  const DraftKey.quickTake() : this._('quick-take');

  const DraftKey.post(String postId) : this._('post/$postId');

  /// A post the site has not heard of. There can be any number.
  const DraftKey.newPost(String draftId) : this._('new-post/$draftId');
  const DraftKey.bio(String userSlug) : this._('bio/$userSlug');
  const DraftKey.message(String conversationId)
    : this._('message/$conversationId');

  bool get isQuickTake => value == 'quick-take';
  bool get isPost => value.startsWith('post/') || isNewPost;
  bool get isNewPost => value.startsWith('new-post/');
  bool get isMessage => value.startsWith('message/');

  /// The post, comment or topic that a comment is for, or is.
  CommentDraftSubject? get commentSubject => switch (value.split('/')) {
    ['reply', final postId, 'null'] when postId != 'null' => (
      kind: CommentDraftKind.comment,
      id: postId,
    ),
    ['reply', final postId, 'answer'] => (
      kind: CommentDraftKind.answer,
      id: postId,
    ),
    // Which year it is for, only the page of the post knows.
    ['reply', _, 'review'] => null,
    ['reply', _, final parentId] when parentId != 'null' => (
      kind: CommentDraftKind.reply,
      id: parentId,
    ),
    ['topic', final id] => (kind: CommentDraftKind.topic, id: id),
    ['edit', final id] => (kind: CommentDraftKind.edit, id: id),
    _ => null,
  };

  /// The page to continue writing on, for drafts that have one of their own.
  String? get location => switch (value.split('/')) {
    ['new-post', final id] => '/compose/post?draft=$id',
    ['post', final id] => '/compose/post?id=$id',
    ['message', final id] => '/inbox/$id',
    ['bio', final slug] => '/users/$slug',
    ['reply', final postId, 'review'] => '/posts/$postId',
    _ => null,
  };
}

enum CommentDraftKind { comment, answer, reply, topic, edit }

typedef CommentDraftSubject = ({CommentDraftKind kind, String id});

class LocalDraft extends Equatable {
  const LocalDraft(this.key, this.text, this.updatedAt, {this.base});

  LocalDraft._fromRow(Map<String, Object?> row)
    : this(
        DraftKey._(row['key']! as String),
        row['text']! as String,
        DateTime.fromMillisecondsSinceEpoch(row['updated_at']! as int),
        base: row['base'] as String?,
      );

  final DraftKey key;
  final String text;
  final DateTime updatedAt;

  /// What the site had when this was begun, if it is an edit.
  final String? base;

  @override
  List<Object?> get props => [key, text, updatedAt, base];
}

/// Keeps text the user has typed but not sent, so nothing is ever lost to a
/// failed request, a phone call or a closed sheet.
///
/// Drafts belong to the account that wrote them. Nobody else sees them, but
/// they are still there when it signs in again.
class DraftStore {
  DraftStore(this._db, {String? account}) : _account = account ?? '';

  final Database _db;
  final String _account;

  Future<LocalDraft?> find(DraftKey key) async {
    final rows = await _db.query(
      'drafts',
      where: 'account = ? AND key = ?',
      whereArgs: [_account, key.value],
    );
    return rows.isEmpty ? null : LocalDraft._fromRow(rows.first);
  }

  Future<String?> read(DraftKey key) async => (await find(key))?.text;

  /// Saves [text], or discards the draft when it is blank. An edit comes with
  /// the [base] it was begun from.
  Future<void> write(DraftKey key, String text, {String? base}) {
    if (text.trim().isEmpty) return discard(key);
    return _db.insert('drafts', {
      'account': _account,
      'key': key.value,
      'text': text,
      'base': base,
      'updated_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> discard(DraftKey key) => _db.delete(
    'drafts',
    where: 'account = ? AND key = ?',
    whereArgs: [_account, key.value],
  );

  Future<List<LocalDraft>> all() async {
    final rows = await _db.query(
      'drafts',
      where: 'account = ?',
      whereArgs: [_account],
      orderBy: 'updated_at DESC',
    );
    return rows.map(LocalDraft._fromRow).toList();
  }
}
