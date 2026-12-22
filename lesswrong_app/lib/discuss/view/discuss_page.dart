import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/app/view/tab_reselection.dart';
import 'package:lesswrong_app/comment/widgets/comment_card.dart';
import 'package:lesswrong_app/compose/comment_composer.dart';
import 'package:lesswrong_app/discuss/widgets/discussion_card.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// What people are saying across the site.
class DiscussPage extends StatefulWidget {
  const DiscussPage({super.key});

  @override
  State<DiscussPage> createState() => _DiscussPageState();
}

class _DiscussPageState extends State<DiscussPage>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 3, vsync: this)
    ..addListener(() => setState(() {}));
  final CommentsRepository _comments = getIt<CommentsRepository>();

  late final PagedCubit<Comment> _quickTakes = _feed(CommentFeed.quickTakes);

  @override
  void initState() {
    super.initState();
    unawaited(_quickTakes.load());
  }

  @override
  void dispose() {
    _tabs.dispose();
    unawaited(_quickTakes.close());
    super.dispose();
  }

  Future<void> _write() async {
    final comment = await showCommentComposer(
      context,
      const ComposeQuickTake(),
    );
    if (comment == null || !mounted) return;
    _quickTakes.update((quickTakes) => [comment, ...quickTakes]);
    _tabs.animateTo(0);
  }

  PagedCubit<Comment> _feed(CommentFeed feed) => PagedCubit(
    firstPage: (limit) => _comments.watchFeed(feed, limit: limit),
    nextPage: (offset, limit) =>
        _comments.fetchFeed(feed, offset: offset, limit: limit),
    idOf: (comment) => comment.id,
    pageSize: 20,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.tabDiscuss),
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(text: l10n.discussQuickTakes),
            Tab(text: l10n.discussPopular),
            Tab(text: l10n.discussRecent),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        tooltip: l10n.composeQuickTake,
        onPressed: _write,
        child: const Icon(Icons.edit_rounded),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          BlocProvider.value(
            value: _quickTakes,
            child: _FeedTab<Comment>(
              isActive: _tabs.index == 0,
              itemBuilder: (_, comment) => CommentCard(
                comment,
                key: ValueKey(comment.id),
                showPost: false,
              ),
            ),
          ),
          PagedProvider(
            create: () => _feed(CommentFeed.popular),
            child: _FeedTab<Comment>(
              isActive: _tabs.index == 1,
              itemBuilder: (_, comment) =>
                  CommentCard(comment, key: ValueKey(comment.id)),
            ),
          ),
          PagedProvider(
            create: () =>
                PagedCubit.byCursor<DiscussionThread, DiscussionCursor>(
                  firstPage: (limit) =>
                      _comments.watchRecentDiscussion(limit: limit),
                  nextPage: (cursor, limit) =>
                      _comments.fetchRecentDiscussion(cursor, limit: limit),
                  idOf: (thread) => thread.id,
                  pageSize: 15,
                ),
            child: _FeedTab<DiscussionThread>(
              isActive: _tabs.index == 2,
              itemBuilder: (_, thread) =>
                  DiscussionCard(thread, key: ValueKey(thread.id)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Keeps its list and place while another tab is showing.
class _FeedTab<T> extends StatefulWidget {
  const _FeedTab({
    required this.itemBuilder,
    required this.isActive,
    super.key,
  });

  final Widget Function(BuildContext context, T item) itemBuilder;
  final bool isActive;

  @override
  State<_FeedTab<T>> createState() => _FeedTabState<T>();
}

class _FeedTabState<T> extends State<_FeedTab<T>>
    with AutomaticKeepAliveClientMixin {
  final _scroll = ScrollController();

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ScrollsToTopOnReselect(
      controller: _scroll,
      isActive: widget.isActive,
      onAlreadyAtTop: context.read<PagedCubit<T>>().load,
      child: PagedView<T>(
        controller: _scroll,
        emptyIcon: Icons.forum_outlined,
        itemBuilder: widget.itemBuilder,
      ),
    );
  }
}
