import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/models/post.dart';
import 'package:sqflite/sqflite.dart';

/// A place in a post: the topmost visible block, and how far it is scrolled.
///
/// Anchored to content rather than to pixels, so it survives a change of font
/// size, device rotation or a different device.
class ReadingPosition extends Equatable {
  const ReadingPosition({
    this.block = 0,
    this.alignment = 0,
    this.fraction = 0,
  });

  final int block;

  /// How much of [block] lies above the top of the viewport, from 0 to 1.
  final double alignment;

  /// Overall progress through the post, from 0 to 1.
  final double fraction;

  @override
  List<Object?> get props => [block, alignment, fraction];
}

/// What this device remembers about reading one post.
class Reading extends Equatable {
  const Reading({
    required this.post,
    required this.position,
    required this.openedAt,
    this.previousOpenedAt,
    this.listenedTo = Duration.zero,
  });

  /// Just enough of the post to list it in the history.
  final Post post;
  final ReadingPosition position;
  final DateTime openedAt;

  /// The visit before the current one. Comments since then are new.
  final DateTime? previousOpenedAt;

  /// How far into its narration the post was heard.
  final Duration listenedTo;

  /// Started, but not finished.
  bool get isInProgress => position.fraction > 0.03 && position.fraction < 0.95;

  @override
  List<Object?> get props => [
    post,
    position,
    openedAt,
    previousOpenedAt,
    listenedTo,
  ];
}

/// Remembers which posts were read, and how far.
class ReadingStore {
  ReadingStore(this._db);

  /// Returning within this window continues the same visit, so stepping out to
  /// a link does not clear the "new" markers.
  static const _sameVisit = Duration(minutes: 30);

  final Database _db;
  final _changes = StreamController<void>.broadcast();

  /// Fires after anything here was written.
  Stream<void> get changes => _changes.stream;

  void _notify() => _changes.add(null);

  /// Records that [post] was opened now, and returns what is known about it.
  Future<Reading> open(Post post, {DateTime? now}) async {
    final time = now ?? DateTime.now();
    final existing = await read(post.id);
    final isSameVisit =
        existing != null && time.difference(existing.openedAt) < _sameVisit;
    final previous = isSameVisit
        ? existing.previousOpenedAt
        : existing?.openedAt;
    await _db.rawInsert(
      '''
      INSERT INTO readings
        (post_id, title, slug, author, opened_at, previous_opened_at)
      VALUES (?, ?, ?, ?, ?, ?)
      ON CONFLICT (post_id) DO UPDATE SET
        title = excluded.title, slug = excluded.slug,
        author = excluded.author, opened_at = excluded.opened_at,
        previous_opened_at = excluded.previous_opened_at
      ''',
      [
        post.id,
        post.title,
        post.slug,
        post.author?.displayName ?? '',
        time.millisecondsSinceEpoch,
        previous?.millisecondsSinceEpoch,
      ],
    );
    _notify();
    return Reading(
      post: post,
      position: existing?.position ?? const ReadingPosition(),
      openedAt: time,
      previousOpenedAt: previous,
      listenedTo: existing?.listenedTo ?? Duration.zero,
    );
  }

  Future<Reading?> read(String postId) async {
    final rows = await _db.query(
      'readings',
      where: 'post_id = ?',
      whereArgs: [postId],
    );
    return rows.isEmpty ? null : _fromRow(rows.first);
  }

  Future<void> savePosition(String postId, ReadingPosition position) =>
      _update(postId, {
        'block': position.block,
        'alignment': position.alignment,
        'fraction': position.fraction,
      });

  Future<void> saveListenedTo(String postId, Duration position) =>
      _update(postId, {'listened_ms': position.inMilliseconds});

  Future<void> _update(String postId, Map<String, Object?> values) async {
    await _db.update(
      'readings',
      values,
      where: 'post_id = ?',
      whereArgs: [postId],
    );
    _notify();
  }

  Future<List<Reading>> history({
    int limit = 50,
    int offset = 0,
    bool inProgressOnly = false,
  }) async {
    final rows = await _db.query(
      'readings',
      where: inProgressOnly ? 'fraction > 0.03 AND fraction < 0.95' : null,
      orderBy: 'opened_at DESC',
      limit: limit,
      offset: offset,
    );
    return rows.map(_fromRow).toList();
  }

  Future<void> forget(String postId) async {
    await _db.delete('readings', where: 'post_id = ?', whereArgs: [postId]);
    _notify();
  }

  Future<void> clear() async {
    await _db.delete('readings');
    _notify();
  }

  static Reading _fromRow(Map<String, Object?> row) {
    final previous = row['previous_opened_at'] as int?;
    return Reading(
      post: Post.remembered(
        id: row['post_id']! as String,
        title: row['title']! as String,
        slug: row['slug']! as String,
        authorName: row['author']! as String,
      ),
      position: ReadingPosition(
        block: row['block']! as int,
        alignment: (row['alignment']! as num).toDouble(),
        fraction: (row['fraction']! as num).toDouble(),
      ),
      openedAt: DateTime.fromMillisecondsSinceEpoch(row['opened_at']! as int),
      previousOpenedAt: previous == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(previous),
      listenedTo: Duration(milliseconds: row['listened_ms']! as int),
    );
  }
}
