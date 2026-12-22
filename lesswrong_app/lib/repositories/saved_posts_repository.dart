import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/comments_repository.dart';
import 'package:lesswrong_app/repositories/posts_repository.dart';
import 'package:lesswrong_app/storage/storage.dart';

/// Downloads posts, with their discussion, for reading without a connection.
class SavedPostsRepository {
  SavedPostsRepository(this._api, this._cache, this._store);

  final CachedApi _api;
  final DocumentCache _cache;
  final SavedPostsStore _store;

  Future<Set<String>> savedIds() => _store.ids();

  Future<List<Post>> all() async => [
    for (final json in await _store.all()) Post.fromJson(json),
  ];

  /// Saves a post and returns its HTML, so that its images can be fetched too.
  Future<String> save(String postId) async {
    final postQuery = PostsRepository.postQuery(postId);
    final commentsQuery = CommentsRepository.postCommentsQuery(postId);
    final responses = await Future.wait([
      _api.fetch(postQuery),
      _api.fetch(commentsQuery),
    ]);
    final post = responses.first.object('post')?.object('result');
    if (post == null) throw const NotFoundException();
    await _cache.setPinned([
      postQuery.cacheKey,
      commentsQuery.cacheKey,
    ], pinned: true);

    final html = post.object('contents')?.string('html') ?? '';
    await _store.add(postId, {
      ...post,
      // The body is in the pinned document; no need to keep it twice.
      'contents': {...?post.object('contents')}..remove('html'),
      'glossary': null,
    });
    return html;
  }

  Future<void> remove(String postId) async {
    await _store.remove(postId);
    await _cache.setPinned([
      PostsRepository.postQuery(postId).cacheKey,
      CommentsRepository.postCommentsQuery(postId).cacheKey,
    ], pinned: false);
  }
}
