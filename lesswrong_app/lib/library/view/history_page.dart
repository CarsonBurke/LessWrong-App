import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/feed/widgets/post_tile.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// What was read: on this device, with how far, and on the account.
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key});

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  final ReadingStore _store = getIt<ReadingStore>();
  late final _readings = PagedCubit<Reading>(
    firstPage: (limit) =>
        Stream.fromFuture(_store.history(limit: limit)).map(Snapshot.new),
    nextPage: (offset, limit) => _store.history(offset: offset, limit: limit),
    idOf: (reading) => reading.post.id,
    pageSize: 50,
  );

  @override
  void initState() {
    super.initState();
    unawaited(_readings.load());
  }

  @override
  void dispose() {
    unawaited(_readings.close());
    super.dispose();
  }

  Future<void> _clear() async {
    final l10n = context.l10n;
    final isSure = await confirm(
      context,
      title: l10n.historyClearTitle,
      message: l10n.historyClearMessage,
      action: l10n.historyClear,
    );
    if (!isSure) return;
    await _store.clear();
    await _readings.load();
  }

  Future<void> _forget(Reading reading) async {
    _readings.update(
      (readings) => [
        for (final item in readings)
          if (item.post.id != reading.post.id) item,
      ],
    );
    await _store.forget(reading.post.id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isSignedIn = context.watchAccountId() != null;
    final onDevice = BlocProvider.value(
      value: _readings,
      child: PagedView<Reading>(
        emptyIcon: Icons.history_rounded,
        emptyTitle: l10n.historyEmpty,
        itemBuilder: (context, reading) => Dismissible(
          key: ValueKey(reading.post.id),
          background: ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
          ),
          onDismissed: (_) => unawaited(_forget(reading)),
          child: PostTile(
            reading.post,
            isSwipeable: false,
            progress: reading.position.fraction,
          ),
        ),
      ),
    );
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.history),
          actions: [
            IconButton(
              tooltip: l10n.historyClear,
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: _clear,
            ),
          ],
          bottom: isSignedIn
              ? TabBar(
                  tabs: [
                    Tab(text: l10n.historyThisDevice),
                    Tab(text: l10n.historyAccount),
                  ],
                )
              : null,
        ),
        body: isSignedIn
            ? TabBarView(
                children: [
                  KeptAlive(child: onDevice),
                  const KeptAlive(child: _AccountHistory()),
                ],
              )
            : onDevice,
      ),
    );
  }
}

class _AccountHistory extends StatelessWidget {
  const _AccountHistory();

  @override
  Widget build(BuildContext context) => PagedProvider(
    create: () => PagedCubit.single(
      load: () => getIt<PostsRepository>().watchReadHistory(limit: 100),
      idOf: (post) => post.id,
    ),
    child: PagedView<Post>(
      emptyIcon: Icons.history_rounded,
      emptyTitle: context.l10n.historyEmpty,
      itemBuilder: (_, post) => PostTile(post, key: ValueKey(post.id)),
    ),
  );
}
