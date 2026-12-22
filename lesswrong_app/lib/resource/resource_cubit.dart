import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/api_exception.dart';
import 'package:lesswrong_app/resource/snapshot.dart';

/// One thing being shown: what we have, and how the request is going.
///
/// The two are independent. A page can show yesterday's copy while loading, or
/// keep it on screen after a failure.
class ResourceState<T> extends Equatable {
  const ResourceState({
    this.data,
    this.cachedAt,
    this.isLoading = false,
    this.error,
  });

  final T? data;

  /// Set while [data] is a stored copy rather than the server's latest.
  final DateTime? cachedAt;
  final bool isLoading;
  final ApiException? error;

  @override
  List<Object?> get props => [data, cachedAt, isLoading, error];
}

/// Loads a [ResourceState] from a stream that yields the cached copy first and
/// the server's answer second.
class ResourceCubit<T> extends Cubit<ResourceState<T>> {
  ResourceCubit(this._watch) : super(ResourceState<T>());

  final Stream<Snapshot<T>> Function() _watch;
  StreamSubscription<Snapshot<T>>? _subscription;
  Completer<void>? _load;

  /// Loads or reloads, keeping whatever is already on screen. Completes when
  /// the server has answered, so it can drive a pull-to-refresh, or when a
  /// newer load takes over.
  Future<void> load() async {
    if (isClosed) return;
    final done = Completer<void>();
    final previous = _load;
    _load = done;
    // Not awaited: that would wait for the request under way.
    unawaited(_subscription?.cancel());
    if (previous != null && !previous.isCompleted) previous.complete();
    final hadData = state.data != null;
    emit(
      ResourceState(
        data: state.data,
        cachedAt: state.cachedAt,
        isLoading: true,
      ),
    );

    _subscription = _watch().listen(
      (snapshot) {
        // While refreshing, the cached copy is no news.
        if (hadData && !snapshot.isFresh) return;
        emit(
          ResourceState(
            data: snapshot.data,
            cachedAt: snapshot.cachedAt,
            isLoading: !snapshot.isFresh,
          ),
        );
      },
      onError: (Object error, StackTrace stackTrace) {
        final failure = error is ApiException
            ? error
            : MalformedResponseException('$error');
        if (error is! ApiException) addError(error, stackTrace);
        emit(
          ResourceState(
            data: state.data,
            cachedAt: state.cachedAt,
            error: failure,
          ),
        );
      },
      onDone: () {
        if (state.isLoading) {
          emit(ResourceState(data: state.data, cachedAt: state.cachedAt));
        }
        done.complete();
      },
    );
    return done.future;
  }

  /// Applies a local change, such as an edit that has just been saved.
  void update(T Function(T data) change) {
    final data = state.data;
    if (data == null) return;
    emit(
      ResourceState(
        data: change(data),
        cachedAt: state.cachedAt,
        isLoading: state.isLoading,
        error: state.error,
      ),
    );
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
