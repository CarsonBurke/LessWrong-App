import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/api/api_exception.dart';
import 'package:lesswrong_app/resource/snapshot.dart';

/// Part of a list, and where the next part starts.
class ListPage<T> extends Equatable {
  const ListPage(this.items, {this.next});

  final List<T> items;

  /// Whatever the server needs to continue from here, or `null` at the end.
  final Object? next;

  @override
  List<Object?> get props => [items, next];
}

/// A list that grows as the reader scrolls.
class PagedState<T> extends Equatable {
  const PagedState({
    this.items = const [],
    this.cachedAt,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = true,
    this.error,
    this.moreError,
  });

  final List<T> items;

  /// Set while [items] is a stored copy rather than the server's latest.
  final DateTime? cachedAt;

  /// The first page is on its way.
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;

  /// Why [items] could not be loaded, or could not be refreshed.
  final ApiException? error;

  /// Why nothing could be added to [items].
  final ApiException? moreError;

  /// Loaded successfully, and there is nothing.
  bool get isEmpty => items.isEmpty && !isLoading && error == null && !hasMore;

  PagedState<T> copyWith({
    List<T>? items,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    DateTime? Function()? cachedAt,
    ApiException? Function()? error,
    ApiException? Function()? moreError,
  }) => PagedState(
    items: items ?? this.items,
    cachedAt: cachedAt == null ? this.cachedAt : cachedAt(),
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    hasMore: hasMore ?? this.hasMore,
    error: error == null ? this.error : error(),
    moreError: moreError == null ? this.moreError : moreError(),
  );

  @override
  List<Object?> get props => [
    items,
    cachedAt,
    isLoading,
    isLoadingMore,
    hasMore,
    error,
    moreError,
  ];
}

/// Loads pages of [T] on demand.
///
/// Feeds shift while they are being read, so later pages can repeat items from
/// earlier ones; duplicates by id are dropped.
class PagedCubit<T> extends Cubit<PagedState<T>> {
  /// A list that is continued by counting how much of it has been seen.
  ///
  /// The server leaves out what the reader may not see, so a short page does
  /// not mean the last one; only an empty page does.
  PagedCubit({
    required Stream<Snapshot<List<T>>> Function(int limit) firstPage,
    required Future<List<T>> Function(int offset, int limit) nextPage,
    required Object Function(T item) idOf,
    int pageSize = 25,
  }) : this._(
         firstPage: (limit) => firstPage(limit).mapData(
           (items) =>
               ListPage(items, next: items.isEmpty ? null : items.length),
         ),
         nextPage: (next, limit) async {
           final offset = next as int;
           final items = await nextPage(offset, limit);
           return ListPage(
             items,
             next: items.isEmpty ? null : offset + items.length,
           );
         },
         idOf: idOf,
         pageSize: pageSize,
       );

  PagedCubit._({
    required this._firstPage,
    required this._nextPage,
    required this._idOf,
    required this.pageSize,
  }) : super(PagedState<T>());

  /// A list that never has a second page.
  PagedCubit.single({
    required Stream<Snapshot<List<T>>> Function() load,
    required Object Function(T item) idOf,
  }) : this._(
         firstPage: (_) => load().mapData(ListPage.new),
         nextPage: (_, _) async => const ListPage([]),
         idOf: idOf,
         pageSize: 1 << 30,
       );

  /// A list whose pages each say where the next one starts, with a [C].
  static PagedCubit<T> byCursor<T, C extends Object>({
    required Stream<Snapshot<ListPage<T>>> Function(int limit) firstPage,
    required Future<ListPage<T>> Function(C cursor, int limit) nextPage,
    required Object Function(T item) idOf,
    int pageSize = 25,
  }) => PagedCubit._(
    firstPage: firstPage,
    nextPage: (cursor, limit) => nextPage(cursor as C, limit),
    idOf: idOf,
    pageSize: pageSize,
  );

  final Stream<Snapshot<ListPage<T>>> Function(int limit) _firstPage;
  final Future<ListPage<T>> Function(Object next, int limit) _nextPage;
  final Object Function(T item) _idOf;
  final int pageSize;

  StreamSubscription<Snapshot<ListPage<T>>>? _subscription;

  /// Where the next page starts.
  Object? _next;

  /// How many items were dropped by [remove].
  int _removed = 0;

  /// Whether there is more here than the first page.
  bool _hasGrown = false;

  Completer<void>? _load;

  /// Loads or reloads from the top, keeping the current items until new ones
  /// arrive. Completes when the server has answered, or when a newer load
  /// takes over.
  ///
  /// If what is being asked for [isDifferent], as after a new search, the
  /// current items do not stay when the answer is an error.
  Future<void> load({bool isDifferent = false}) async {
    if (isClosed) return;
    final done = Completer<void>();
    final previous = _load;
    _load = done;
    // Not awaited: that would wait for the request under way.
    unawaited(_subscription?.cancel());
    if (previous != null && !previous.isCompleted) previous.complete();
    final hadItems = state.items.isNotEmpty;
    emit(
      state.copyWith(
        isLoading: true,
        isLoadingMore: false,
        error: () => null,
        moreError: () => null,
      ),
    );

    _subscription = _firstPage(pageSize).listen(
      (snapshot) {
        if (hadItems && !isDifferent && !snapshot.isFresh) return;
        final page = snapshot.data;
        _next = page.next;
        _hasGrown = false;
        emit(
          PagedState(
            items: _distinct(const [], page.items),
            cachedAt: snapshot.cachedAt,
            isLoading: !snapshot.isFresh,
            hasMore: page.next != null,
          ),
        );
      },
      onError: (Object error, StackTrace stackTrace) {
        final failure = _asFailure(error, stackTrace);
        // A stored copy of what was asked for may have come in meanwhile.
        final isOutdated = isDifferent && state.cachedAt == null;
        emit(
          isOutdated
              ? PagedState(error: failure)
              : state.copyWith(isLoading: false, error: () => failure),
        );
      },
      onDone: () {
        if (state.isLoading) emit(state.copyWith(isLoading: false));
        done.complete();
      },
    );
    return done.future;
  }

  /// Picks up again after a failure, once there is reason to think that it is
  /// over. Unlike [load] this leaves a long list as it is, since the reader may
  /// be far down in it.
  Future<void> resume() async {
    if (isClosed) return;
    if (!_hasGrown) return load();
    emit(state.copyWith(error: () => null, moreError: () => null));
  }

  Future<void> loadMore() async {
    final next = _next;
    if (next == null ||
        state.isLoading ||
        state.isLoadingMore ||
        !state.hasMore) {
      return;
    }
    final load = _load;
    final removedBefore = _removed;
    emit(state.copyWith(isLoadingMore: true, moreError: () => null));
    try {
      final page = await _nextPage(next, pageSize);
      if (isClosed || load != _load) return;
      final items = _distinct(state.items, page.items);
      _next = _movedUp(page.next, by: _removed - removedBefore);
      _hasGrown = true;
      emit(
        state.copyWith(
          items: items,
          isLoadingMore: false,
          // A whole page of repeats means that the server is going in circles.
          hasMore:
              page.next != null &&
              (page.items.isEmpty || items.length > state.items.length),
        ),
      );
    } on Object catch (error, stackTrace) {
      if (isClosed || load != _load) return;
      emit(
        state.copyWith(
          isLoadingMore: false,
          moreError: () => _asFailure(error, stackTrace),
        ),
      );
    }
  }

  /// Drops an item that is gone from the source as well, where those after it
  /// have moved up.
  void remove(Object id) {
    final items = [
      for (final item in state.items)
        if (_idOf(item) != id) item,
    ];
    final removed = state.items.length - items.length;
    _removed += removed;
    _next = _movedUp(_next, by: removed);
    emit(state.copyWith(items: items));
  }

  static Object? _movedUp(Object? next, {required int by}) =>
      next is int ? next - by : next;

  /// Applies a local change, such as marking an item as read.
  void update(List<T> Function(List<T> items) change) =>
      emit(state.copyWith(items: change(state.items)));

  List<T> _distinct(List<T> existing, List<T> added) {
    final seen = existing.map(_idOf).toSet();
    return [
      ...existing,
      for (final item in added)
        if (seen.add(_idOf(item))) item,
    ];
  }

  ApiException _asFailure(Object error, StackTrace stackTrace) {
    if (error is ApiException) return error;
    // A bug or an unexpected response shape. Report it, and show the reader an
    // error instead of an endless spinner.
    addError(error, stackTrace);
    return MalformedResponseException('$error');
  }

  @override
  Future<void> close() async {
    await _subscription?.cancel();
    return super.close();
  }
}
