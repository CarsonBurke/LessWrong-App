import 'dart:convert';
import 'dart:isolate';

import 'package:lesswrong_app/api/json.dart';
import 'package:sqflite/sqflite.dart';

typedef CachedDocument = ({Json json, DateTime fetchedAt});

/// Least-recently-used cache of raw API responses.
///
/// Holds JSON rather than parsed models, so a change to a model never needs a
/// data migration.
class DocumentCache {
  DocumentCache(this._db, {this.maxBytes = 64 * 1024 * 1024});

  /// Android refuses to read rows beyond its 2 MB cursor window, so long
  /// documents are stored in slices and joined with `substr`.
  static const int _sliceLength = 500 * 1000;
  static const int _isolateThreshold = 48 * 1024;

  final Database _db;
  final int maxBytes;

  /// How often the cache was emptied.
  int _clearings = 0;

  Future<CachedDocument?> read(String key) async {
    final rows = await _db.query(
      'documents',
      columns: ['length(json) AS length', 'fetched_at'],
      where: 'key = ?',
      whereArgs: [key],
    );
    if (rows.isEmpty) return null;

    final length = rows.first['length']! as int;
    final source = StringBuffer();
    for (var start = 0; start < length; start += _sliceLength) {
      final slice = await _db.rawQuery(
        'SELECT substr(json, ?, ?) AS slice FROM documents WHERE key = ?',
        [start + 1, _sliceLength, key],
      );
      // Evicted between the two reads.
      if (slice.isEmpty) return null;
      source.write(slice.first['slice']);
    }
    await _db.update(
      'documents',
      {'used_at': DateTime.now().millisecondsSinceEpoch},
      where: 'key = ?',
      whereArgs: [key],
    );

    try {
      return (
        json: await _decode(source.toString()),
        fetchedAt: DateTime.fromMillisecondsSinceEpoch(
          rows.first['fetched_at']! as int,
        ),
      );
    } on FormatException {
      // A torn or damaged row is just a cache miss.
      return null;
    }
  }

  /// Stores [json], over an earlier copy unless told not to [replace] it.
  Future<void> write(String key, Json json, {bool replace = true}) async {
    final clearings = _clearings;
    final source = await _encode(json);
    // It belonged to what was cleared away in the meantime.
    if (clearings != _clearings) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.rawInsert(
      '''
      INSERT INTO documents (key, json, size, fetched_at, used_at)
      VALUES (?, ?, ?, ?, ?)
      ON CONFLICT (key) DO UPDATE SET
        json = excluded.json, size = excluded.size,
        fetched_at = excluded.fetched_at, used_at = excluded.used_at
        WHERE ?
      ''',
      [key, source, source.length, now, now, if (replace) 1 else 0],
    );
  }

  /// Exempts [keys] from eviction, or makes them ordinary again.
  Future<void> setPinned(Iterable<String> keys, {required bool pinned}) async {
    final batch = _db.batch();
    for (final key in keys) {
      batch.update(
        'documents',
        {'pinned': pinned ? 1 : 0},
        where: 'key = ?',
        whereArgs: [key],
      );
    }
    await batch.commit(noResult: true);
  }

  /// Drops the least recently used documents until the cache fits
  /// [maxBytes]. Meant to run once, some time after launch.
  Future<void> evict() => _db.rawDelete(
    '''
    DELETE FROM documents WHERE key IN (
      SELECT key FROM (
        SELECT key, SUM(size) OVER (ORDER BY used_at DESC, key) AS running
        FROM documents WHERE pinned = 0
      ) WHERE running > ?
    )
    ''',
    [maxBytes],
  );

  /// Forgets everything that is not part of a saved post. Called whenever the
  /// account changes, since responses depend on who asked.
  Future<void> clear() {
    _clearings++;
    return _db.delete('documents', where: 'pinned = 0');
  }

  Future<int> size() async =>
      Sqflite.firstIntValue(
        await _db.rawQuery('SELECT SUM(size) FROM documents'),
      ) ??
      0;

  static Future<Json> _decode(String source) async {
    Json decode() => (jsonDecode(source) as Map).cast<String, dynamic>();
    return source.length < _isolateThreshold ? decode() : Isolate.run(decode);
  }

  static Future<String> _encode(Json json) async {
    // Encoding cost tracks the amount of text, which is not known up front.
    // List lengths are a poor proxy, so this always leaves the UI isolate;
    // JSON maps transfer cheaply.
    return Isolate.run(() => jsonEncode(json));
  }
}
