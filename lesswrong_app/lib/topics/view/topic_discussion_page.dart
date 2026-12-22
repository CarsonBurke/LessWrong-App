import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/comment/cubit/comment_thread_cubit.dart';
import 'package:lesswrong_app/comment/widgets/thread_sliver.dart';
import 'package:lesswrong_app/compose/comment_composer.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/reader/widgets/comments_header.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

/// What people say about a topic's article.
class TopicDiscussionPage extends StatelessWidget {
  const TopicDiscussionPage(this.slug, {this.commentId, super.key});

  final String slug;

  /// A comment to open at.
  final String? commentId;

  @override
  Widget build(BuildContext context) => ResourceProvider<WikiPage>(
    watch: () => getIt<TagsRepository>().watchPage(slug),
    child: Builder(
      builder: (context) {
        final page = context.watch<ResourceCubit<WikiPage>>().state;
        final tag = page.data?.tag;
        final error = page.error;
        final userId = context.watchAccountId();
        return Scaffold(
          appBar: AppBar(title: Text(tag?.name ?? context.l10n.discussion)),
          body: tag != null
              ? BlocProvider(
                  key: ValueKey(userId),
                  create: (_) {
                    final cubit = CommentThreadCubit(
                      () => getIt<CommentsRepository>().watchForTag(tag.id),
                      focusedId: commentId,
                      userId: userId,
                    );
                    unawaited(cubit.load());
                    return cubit;
                  },
                  child: _Discussion(tag),
                )
              : error != null
              ? AppErrorView(
                  error: error,
                  onRetry: context.read<ResourceCubit<WikiPage>>().load,
                )
              : const Center(child: BrandedProgressIndicator()),
        );
      },
    ),
  );
}

class _Discussion extends StatefulWidget {
  const _Discussion(this.tag);

  final TagBrief tag;

  @override
  State<_Discussion> createState() => _DiscussionState();
}

class _DiscussionState extends State<_Discussion> {
  final _scroll = ScrollController();
  final _list = ListController();
  bool _hasPositioned = false;

  @override
  void dispose() {
    _scroll.dispose();
    _list.dispose();
    super.dispose();
  }

  Future<void> _write() async {
    final comment = await showCommentComposer(
      context,
      ComposeComment(tagId: widget.tag.id),
    );
    if (comment == null || !mounted) return;
    context.read<CommentThreadCubit>()
      ..put(comment)
      ..reveal(comment.id);
    _reveal(comment.id);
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
  Widget build(BuildContext context) =>
      BlocListener<CommentThreadCubit, CommentThreadState>(
        listener: _onLoaded,
        child: RefreshView(
          onRefresh: context.read<CommentThreadCubit>().load,
          child: CustomScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverReadableWidth(
                sliver: SliverToBoxAdapter(
                  child: CommentsHeader(
                    onWrite: ({required isAnswer}) => unawaited(_write()),
                  ),
                ),
              ),
              ThreadSliver(controller: _list, onReveal: _reveal),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: MediaQuery.paddingOf(context).bottom + AppSpacing.xxl,
                ),
              ),
            ],
          ),
        ),
      );
}
