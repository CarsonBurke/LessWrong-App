import 'package:sqflite/sqflite.dart';

/// Recent searches, most recent first.
class SearchHistoryStore {
  SearchHistoryStore(this._db);

  static const _limit = 12;

  final Database _db;

  Future<List<String>> recent() async {
    final rows = await _db.query(
      'searches',
      orderBy: 'used_at DESC',
      limit: _limit,
    );
    return [for (final row in rows) row['query']! as String];
  }

  Future<void> add(String query) => _db.insert('searches', {
    'query': query,
    'used_at': DateTime.now().millisecondsSinceEpoch,
  }, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> remove(String query) =>
      _db.delete('searches', where: 'query = ?', whereArgs: [query]);

  Future<void> clear() => _db.delete('searches');
}
