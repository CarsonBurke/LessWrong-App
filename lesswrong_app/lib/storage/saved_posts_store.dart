import 'dart:convert';

import 'package:lesswrong_app/api/json.dart';
import 'package:sqflite/sqflite.dart';

/// The list of posts kept for offline reading.
///
/// Only the list entries live here. The bodies and comments are ordinary
/// cached documents, pinned so that they are never evicted.
class SavedPostsStore {
  SavedPostsStore(this._db);

  final Database _db;

  Future<void> add(String postId, Json listEntry) => _db.insert('saved_posts', {
    'post_id': postId,
    'json': jsonEncode(listEntry),
    'saved_at': DateTime.now().millisecondsSinceEpoch,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> remove(String postId) =>
      _db.delete('saved_posts', where: 'post_id = ?', whereArgs: [postId]);

  Future<Set<String>> ids() async {
    final rows = await _db.query('saved_posts', columns: ['post_id']);
    return {for (final row in rows) row['post_id']! as String};
  }

  Future<List<Json>> all() async {
    final rows = await _db.query('saved_posts', orderBy: 'saved_at DESC');
    return [
      for (final row in rows)
        (jsonDecode(row['json']! as String) as Map).cast<String, dynamic>(),
    ];
  }
}
