import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/content/content_parser.dart';
import 'package:lesswrong_app/content/image_cache.dart';
import 'package:lesswrong_app/content/image_urls.dart';
import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';

class SavedPostsState extends Equatable {
  const SavedPostsState({
    this.posts = const [],
    this.saving = const {},
    this.failure,
  });

  final List<Post> posts;

  /// Posts being downloaded now.
  final Set<String> saving;

  /// The most recent download that failed.
  final ApiException? failure;

  bool isSaved(String postId) =>
      saving.contains(postId) || posts.any((post) => post.id == postId);

  @override
  List<Object?> get props => [posts, saving, failure];
}

/// Keeps the reader's offline shelf.
class SavedPostsCubit extends Cubit<SavedPostsState> {
  SavedPostsCubit(this._repository, {required this._imageWidth})
    : super(const SavedPostsState());

  final SavedPostsRepository _repository;

  /// Width in pixels at which this device shows images.
  final int Function() _imageWidth;

  Future<void> load() async =>
      emit(SavedPostsState(posts: await _repository.all()));

  Future<void> save(String postId) async {
    if (state.isSaved(postId)) return;
    emit(
      SavedPostsState(posts: state.posts, saving: {...state.saving, postId}),
    );
    ApiException? failure;
    try {
      final html = await _repository.save(postId);
      unawaited(_downloadImages(html));
    } on ApiException catch (error) {
      failure = error;
    }
    final posts = await _repository.all();
    if (isClosed) return;
    emit(
      SavedPostsState(
        posts: posts,
        saving: {...state.saving}..remove(postId),
        failure: failure,
      ),
    );
  }

  Future<void> remove(String postId) async {
    emit(
      SavedPostsState(
        posts: state.posts.where((post) => post.id != postId).toList(),
        saving: state.saving,
      ),
    );
    await _repository.remove(postId);
  }

  /// Images are a bonus: a post whose pictures could not be fetched is still
  /// worth having, so failures are ignored.
  Future<void> _downloadImages(String html) async {
    final document = await ContentParser.parseAsync(html);
    final width = _imageWidth();
    final images = document.blocks.expand(
      (block) => imagesIn(block, withSpoilers: true),
    );
    for (final image in images) {
      final pixels = (width * image.shownWidthFactor).ceil();
      try {
        await ContentImageCache().downloadFile(
          sizedImageUrl(image.url, pixels),
        );
      } on Object {
        continue;
      }
    }
  }
}
