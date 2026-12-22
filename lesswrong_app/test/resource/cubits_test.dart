import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/resource/resource.dart';

void main() {
  final yesterday = DateTime(2026);

  group('ResourceCubit', () {
    test('shows the stored copy until the server answers', () async {
      final server = Completer<Snapshot<int>>();
      final cubit = ResourceCubit<int>(() async* {
        yield Snapshot(1, cachedAt: yesterday);
        yield await server.future;
      });
      final done = cubit.load();
      await pumpEventQueue();
      expect(cubit.state.data, 1);
      expect(cubit.state.isLoading, isTrue);

      server.complete(const Snapshot(2));
      await done;
      expect(cubit.state.data, 2);
      expect(cubit.state.isLoading, isFalse);
      expect(cubit.state.cachedAt, isNull);
    });

    test('keeps the stored copy when the server cannot be reached', () async {
      final cubit = ResourceCubit<int>(() async* {
        yield Snapshot(1, cachedAt: yesterday);
        throw const NetworkException('offline');
      });
      await cubit.load();
      expect(cubit.state.data, 1);
      expect(cubit.state.cachedAt, yesterday);
      expect(cubit.state.error, isA<NetworkException>());
      expect(cubit.state.isLoading, isFalse);
    });

    test('a newer load takes over from one that hangs', () async {
      final streams = [
        StreamController<Snapshot<int>>(),
        StreamController<Snapshot<int>>(),
      ];
      var calls = 0;
      final cubit = ResourceCubit<int>(() => streams[calls++].stream);
      final first = cubit.load();
      final second = cubit.load();
      await first.timeout(const Duration(seconds: 1));

      streams[0].add(const Snapshot(1));
      streams[1].add(const Snapshot(2));
      unawaited(streams[1].close());
      await second;
      expect(cubit.state.data, 2);
    });
  });

  group('PagedCubit', () {
    PagedCubit<int> paged(
      Future<List<int>> Function(int offset) page, {
      int pageSize = 3,
    }) => PagedCubit(
      firstPage: (_) => Stream.fromFuture(page(0).then(Snapshot.new)),
      nextPage: (offset, _) => page(offset),
      idOf: (item) => item,
      pageSize: pageSize,
    );

    test('drops repeats, but counts them towards the offset', () async {
      final offsets = <int>[];
      final cubit = paged((offset) async {
        offsets.add(offset);
        return switch (offset) {
          0 => [1, 2, 3],
          3 => [3, 4, 5],
          _ => [],
        };
      });
      await cubit.load();
      await cubit.loadMore();
      expect(cubit.state.items, [1, 2, 3, 4, 5]);
      await cubit.loadMore();
      expect(offsets, [0, 3, 6]);
      expect(cubit.state.hasMore, isFalse);
    });

    test('skips nothing after items were removed for good', () async {
      final source = [for (var i = 0; i < 9; i++) i];
      final cubit = paged(
        (offset) async => source.skip(offset).take(3).toList(),
      );
      await cubit.load();
      for (final id in [0, 1]) {
        source.remove(id);
        cubit.remove(id);
      }
      await cubit.loadMore();
      expect(cubit.state.items, [2, 3, 4, 5]);
    });

    test('nor when that happens while the next page is loading', () async {
      final source = [for (var i = 0; i < 9; i++) i];
      final gate = Completer<void>();
      final cubit = paged((offset) async {
        final page = source.skip(offset).take(3).toList();
        if (offset == 3) await gate.future;
        return page;
      });
      await cubit.load();
      final more = cubit.loadMore();
      source.remove(0);
      cubit.remove(0);
      gate.complete();
      await more;
      await cubit.loadMore();
      expect(cubit.state.items, [1, 2, 3, 4, 5, 6, 7, 8]);
    });

    test('a short page is not the last', () async {
      final cubit = paged((offset) async => offset == 0 ? [1] : [2]);
      await cubit.load();
      expect(cubit.state.hasMore, isTrue);
    });

    test('a failed page can be tried again', () async {
      var isOnline = false;
      final cubit = paged((offset) async {
        if (offset == 0) return [1];
        if (!isOnline) throw const NetworkException('offline');
        return [2];
      });
      await cubit.load();
      await cubit.loadMore();
      expect(cubit.state.moreError, isA<NetworkException>());
      expect(cubit.state.error, isNull);
      expect(cubit.state.items, [1]);
      isOnline = true;
      await cubit.loadMore();
      expect(cubit.state.items, [1, 2]);
      expect(cubit.state.moreError, isNull);
    });

    test('a long list stays when the connection returns', () async {
      var isOnline = true;
      final cubit = paged((offset) async {
        if (!isOnline) throw const NetworkException('offline');
        return [offset, offset + 1, offset + 2];
      });
      await cubit.load();
      isOnline = false;
      await cubit.load();
      expect(cubit.state.error, isA<NetworkException>());
      isOnline = true;
      await cubit.resume();
      expect(cubit.state.error, isNull);
      expect(cubit.state.items, [0, 1, 2]);

      await cubit.loadMore();
      isOnline = false;
      await cubit.load();
      expect(cubit.state.error, isA<NetworkException>());
      isOnline = true;
      await cubit.resume();
      expect(cubit.state.error, isNull);
      expect(cubit.state.items, [0, 1, 2, 3, 4, 5]);
      await cubit.loadMore();
      expect(cubit.state.items, [0, 1, 2, 3, 4, 5, 6, 7, 8]);
    });

    test('ends where nothing new comes', () async {
      final cubit = paged((_) async => [1, 2, 3]);
      await cubit.load();
      await cubit.loadMore();
      expect(cubit.state.items, [1, 2, 3]);
      expect(cubit.state.hasMore, isFalse);
    });

    test('follows cursors until there is none', () async {
      final asked = <String>[];
      final cubit = PagedCubit.byCursor<int, String>(
        firstPage: (_) =>
            Stream.value(const Snapshot(ListPage([1], next: 'a'))),
        nextPage: (cursor, _) async {
          asked.add(cursor);
          return cursor == 'a'
              ? const ListPage([2], next: 'b')
              : const ListPage([3]);
        },
        idOf: (item) => item,
      );
      await cubit.load();
      await cubit.loadMore();
      await cubit.loadMore();
      await cubit.loadMore();
      expect(cubit.state.items, [1, 2, 3]);
      expect(asked, ['a', 'b']);
    });

    test('never passes old results off as those of a new question', () async {
      var isOnline = true;
      final cubit = paged((_) async {
        if (!isOnline) throw const NetworkException('offline');
        return [1];
      });
      await cubit.load();
      isOnline = false;
      await cubit.load();
      expect(cubit.state.items, [1]);
      await cubit.load(isDifferent: true);
      expect(cubit.state.items, isEmpty);
      expect(cubit.state.error, isA<NetworkException>());
    });

    test('a page asked for before a refresh is dropped', () async {
      final late = Completer<List<int>>();
      final cubit = paged((offset) async => offset == 0 ? [1] : late.future);
      await cubit.load();
      final more = cubit.loadMore();
      await cubit.load();
      late.complete([2]);
      await more;
      expect(cubit.state.items, [1]);
      expect(cubit.state.isLoadingMore, isFalse);
    });
  });
}
