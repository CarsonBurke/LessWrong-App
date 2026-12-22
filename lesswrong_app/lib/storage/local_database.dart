import 'package:sqflite/sqflite.dart';

/// Opens the on-device database and owns its schema.
abstract final class LocalDatabase {
  static const _fileName = 'lesswrong.db';
  static const _version = 3;

  /// [factory] and [path] are injectable so tests can run on the FFI
  /// implementation, in memory.
  static Future<Database> open({DatabaseFactory? factory, String? path}) {
    return (factory ?? databaseFactory).openDatabase(
      path ?? _fileName,
      options: OpenDatabaseOptions(
        version: _version,
        // Write-ahead logging lets the background isolate read while the app
        // writes.
        onConfigure: (db) => db.rawQuery('PRAGMA journal_mode = WAL'),
        onCreate: (db, _) => _create(db),
        onUpgrade: (db, from, _) async {
          if (from < 2) await db.execute('ALTER TABLE drafts ADD base TEXT');
          // There used to be one new post at a time.
          if (from < 3) {
            await db.execute(
              "UPDATE drafts SET key = 'new-post/0' WHERE key = 'post/null'",
            );
          }
        },
      ),
    );
  }

  /// Throws away everything kept in it.
  static Future<void> delete() => databaseFactory.deleteDatabase(_fileName);

  static Future<void> _create(Database db) async {
    final batch = db.batch()
      // Raw API responses, for instant and offline display. Pinned documents
      // belong to saved posts and are never evicted.
      ..execute('''
        CREATE TABLE documents (
          key TEXT PRIMARY KEY,
          json TEXT NOT NULL,
          size INTEGER NOT NULL,
          fetched_at INTEGER NOT NULL,
          used_at INTEGER NOT NULL,
          pinned INTEGER NOT NULL DEFAULT 0
        ) WITHOUT ROWID''')
      ..execute('CREATE INDEX documents_used ON documents (pinned, used_at)')
      // One row per post the reader has opened: where they stopped reading and
      // listening, and when they last looked, which decides which comments
      // count as new.
      ..execute('''
        CREATE TABLE readings (
          post_id TEXT PRIMARY KEY,
          title TEXT NOT NULL,
          slug TEXT NOT NULL,
          author TEXT NOT NULL,
          block INTEGER NOT NULL DEFAULT 0,
          alignment REAL NOT NULL DEFAULT 0,
          fraction REAL NOT NULL DEFAULT 0,
          opened_at INTEGER NOT NULL,
          previous_opened_at INTEGER,
          listened_ms INTEGER NOT NULL DEFAULT 0
        ) WITHOUT ROWID''')
      ..execute('CREATE INDEX readings_opened ON readings (opened_at)')
      ..execute('''
        CREATE TABLE saved_posts (
          post_id TEXT PRIMARY KEY,
          json TEXT NOT NULL,
          saved_at INTEGER NOT NULL
        ) WITHOUT ROWID''')
      ..execute('''
        CREATE TABLE drafts (
          account TEXT NOT NULL,
          key TEXT NOT NULL,
          text TEXT NOT NULL,
          -- What the site had when an edit was begun.
          base TEXT,
          updated_at INTEGER NOT NULL,
          PRIMARY KEY (account, key)
        ) WITHOUT ROWID''')
      ..execute('''
        CREATE TABLE searches (
          query TEXT PRIMARY KEY,
          used_at INTEGER NOT NULL
        ) WITHOUT ROWID''');
    await batch.commit(noResult: true);
  }
}
