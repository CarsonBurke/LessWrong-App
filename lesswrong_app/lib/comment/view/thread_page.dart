import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/comment/cubit/comment_thread_cubit.dart';
import 'package:lesswrong_app/comment/widgets/thread_sliver.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

/// One quick take or comment, with everything said in reply to it.
class ThreadPage extends StatefulWidget {
  const ThreadPage(this.commentId, {super.key});

  final String commentId;

  @override
  State<ThreadPage> createState() => _ThreadPageState();
}

class _ThreadPageState extends State<ThreadPage> {
  Comment? _comment;
  ApiException? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  /// The thread is stored under its first comment, which may not be the one
  /// asked for.
  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final comment = await getIt<CommentsRepository>().fetchComment(
        widget.commentId,
      );
      if (mounted) setState(() => _comment = comment);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final comment = _comment;
    final error = _error;
    if (comment == null) {
      return Scaffold(
        appBar: AppBar(),
        body: error == null
            ? const Center(child: BrandedProgressIndicator())
            : AppErrorView(error: error, onRetry: _load),
      );
    }
    final userId = context.watchAccountId();
    final rootId = comment.topLevelId ?? comment.id;
    return BlocProvider(
      key: ValueKey(userId),
      create: (_) {
        final cubit = CommentThreadCubit(
          () => getIt<CommentsRepository>().watchThread(rootId),
          // Opening the thread at its start needs no highlight.
          focusedId: rootId == comment.id ? null : comment.id,
          userId: userId,
        );
        unawaited(cubit.load());
        return cubit;
      },
      child: _Thread(comment),
    );
  }
}

class _Thread extends StatefulWidget {
  const _Thread(this.comment);

  final Comment comment;

  @override
  State<_Thread> createState() => _ThreadState();
}

class _ThreadState extends State<_Thread> {
  final _scroll = ScrollController();
  final _list = ListController();
  bool _hasPositioned = false;

  @override
  void dispose() {
    _scroll.dispose();
    _list.dispose();
    super.dispose();
  }

  void _reveal(String commentId) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_list.isAttached) return;
        final index = context.read<CommentThreadCubit>().state.indexOf(
          commentId,
        );
        if (index < 0) return;
        _list.jumpToItem(
          index: index,
          scrollController: _scroll,
          alignment: 0,
        );
      });

  void _onLoaded(BuildContext context, CommentThreadState thread) {
    final focusedId = thread.focusedId;
    if (_hasPositioned || focusedId == null || thread.entries.isEmpty) return;
    _hasPositioned = true;
    context.read<CommentThreadCubit>().reveal(focusedId);
    _reveal(focusedId);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<CommentThreadCubit>();
    final comment = widget.comment;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          comment.isShortform ? l10n.quickTake : l10n.commentsTitle,
        ),
        actions: [
          IconButton(
            tooltip: l10n.share,
            icon: const Icon(Icons.share_outlined),
            onPressed: () => shareLocation(comment.location),
          ),
        ],
      ),
      body: BlocConsumer<CommentThreadCubit, CommentThreadState>(
        listener: _onLoaded,
        builder: (context, thread) {
          final error = thread.error;
          return RefreshView(
            onRefresh: cubit.load,
            child: CustomScrollView(
              controller: _scroll,
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                if (comment.postTitle.isNotEmpty && !comment.isShortform)
                  SliverToBoxAdapter(
                    child: ReadableWidth(
                      child: ListTile(
                        title: Text(
                          comment.postTitle,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => context.push(comment.location),
                      ),
                    ),
                  ),
                if (error != null && thread.entries.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: AppErrorView(error: error, onRetry: cubit.load),
                  )
                else if (thread.entries.isEmpty)
                  const SliverToBoxAdapter(child: SkeletonList(itemCount: 5)),
                ThreadSliver(controller: _list, onReveal: _reveal),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height:
                        MediaQuery.paddingOf(context).bottom + AppSpacing.xxl,
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
