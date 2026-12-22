import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/app/view/tab_reselection.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/discuss/widgets/discussion_card.dart';
import 'package:lesswrong_app/feed/widgets/continue_card.dart';
import 'package:lesswrong_app/feed/widgets/post_tile.dart';
import 'package:lesswrong_app/feed/widgets/spotlight_card.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/settings/cubit/settings_cubit.dart';
import 'package:lesswrong_app/settings/topic_filters.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// The lists of posts on the home tab.
enum HomeFeed {
  recommended(isPersonal: true),
  following(isPersonal: true),
  frontpage,
  latest,
  curated,
  top;

  const HomeFeed({this.isPersonal = false});

  /// Whether it takes an account.
  final bool isPersonal;
}

/// The home tab: a choice of feeds, each kept where the reader left it.
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  HomeFeed _selected = HomeFeed.frontpage;
  TopPeriod _period = TopPeriod.week;

  /// Feeds opened so far. Others are not loaded until they are asked for.
  final Set<HomeFeed> _opened = {HomeFeed.frontpage};

  void _select(HomeFeed feed) => setState(() {
    _selected = feed;
    _opened.add(feed);
  });

  PagedCubit<Post> _createPosts(HomeFeed feed, FilterSettings filters) {
    final posts = getIt<PostsRepository>();
    if (feed == HomeFeed.recommended) {
      return PagedCubit.byCursor<Post, RecommendationCursor>(
        firstPage: (limit) => posts.watchRecommended(limit: limit),
        nextPage: (cursor, limit) =>
            posts.fetchMoreRecommended(cursor, limit: limit),
        idOf: (post) => post.id,
        pageSize: 20,
      );
    }
    final source = switch (feed) {
      HomeFeed.latest => const PostFeed.latest(),
      HomeFeed.curated => const PostFeed.curated(),
      HomeFeed.top => PostFeed.top(_period),
      _ => PostFeed.frontpage(filters),
    };
    return PagedCubit(
      firstPage: (limit) => posts.watchFeed(source, limit: limit),
      nextPage: (offset, limit) =>
          posts.fetchFeed(source, offset: offset, limit: limit),
      idOf: (post) => post.id,
    );
  }

  static PagedCubit<DiscussionThread> _createFollowing() {
    final comments = getIt<CommentsRepository>();
    return PagedCubit.byCursor<DiscussionThread, DiscussionCursor>(
      firstPage: (limit) => comments.watchFollowing(limit: limit),
      nextPage: (cursor, limit) =>
          comments.fetchFollowing(cursor, limit: limit),
      idOf: (thread) => thread.id,
      pageSize: 20,
    );
  }

  @override
  Widget build(BuildContext context) {
    final userId = context.watchAccountId();
    final feeds = [
      for (final feed in HomeFeed.values)
        if (!feed.isPersonal || userId != null) feed,
    ];
    final selected = feeds.contains(_selected) ? _selected : feeds.first;
    final filters = context.watchFilters();

    Widget view(HomeFeed feed) {
      // Any of these changing means different posts.
      final key = ValueKey((
        feed,
        userId,
        feed == HomeFeed.top ? _period : null,
        feed == HomeFeed.frontpage ? filters : null,
      ));
      final header = [
        _FeedBar(
          feeds: feeds,
          selected: selected,
          period: _period,
          onSelected: _select,
          onPeriodChanged: (period) => setState(() => _period = period),
        ),
        if (feed == HomeFeed.frontpage) ...const [
          SliverToBoxAdapter(child: ContinueCard()),
          SliverToBoxAdapter(child: SpotlightCard()),
        ],
      ];
      final isActive = feed == selected;
      if (feed == HomeFeed.following) {
        return _FeedView<DiscussionThread>(
          key: key,
          create: _createFollowing,
          postOf: (thread) => thread.post,
          isActive: isActive,
          header: header,
          emptyIcon: Icons.people_outline_rounded,
          emptyTitle: context.l10n.followingEmpty,
          emptyMessage: context.l10n.followingEmptyMessage,
          emptyAction: FilledButton.tonal(
            onPressed: () => context.push('/search?in=users'),
            child: Text(context.l10n.messageFindPerson),
          ),
          itemBuilder: (thread) =>
              DiscussionCard(thread, key: ValueKey(thread.id)),
        );
      }
      return _FeedView<Post>(
        key: key,
        create: () => _createPosts(feed, filters),
        postOf: (post) => post,
        canHideRead: true,
        isActive: isActive,
        header: header,
        itemBuilder: (post) => PostTile(post, key: ValueKey(post.id)),
      );
    }

    return Scaffold(
      // The bar leaves as one scrolls. Posts should not end up behind the
      // status bar in its place.
      body: SafeArea(
        bottom: false,
        child: IndexedStack(
          index: feeds.indexOf(selected),
          children: [
            for (final feed in feeds)
              if (_opened.contains(feed) || feed == selected)
                view(feed)
              else
                const SizedBox.shrink(),
          ],
        ),
      ),
    );
  }
}

class _FeedView<T> extends StatefulWidget {
  const _FeedView({
    required this.create,
    required this.postOf,
    required this.itemBuilder,
    required this.isActive,
    required this.header,
    this.canHideRead = false,
    this.emptyIcon = Icons.done_all_rounded,
    this.emptyTitle,
    this.emptyMessage,
    this.emptyAction,
    super.key,
  });

  final PagedCubit<T> Function() create;
  final Post Function(T item) postOf;
  final Widget Function(T item) itemBuilder;
  final bool isActive;
  final List<Widget> header;

  /// Whether there is nothing to see in posts that have been read.
  final bool canHideRead;
  final IconData emptyIcon;
  final String? emptyTitle;
  final String? emptyMessage;
  final Widget? emptyAction;

  @override
  State<_FeedView<T>> createState() => _FeedViewState<T>();
}

class _FeedViewState<T> extends State<_FeedView<T>> {
  final _scroll = ScrollController();
  late final PagedCubit<T> _items = widget.create();

  @override
  void initState() {
    super.initState();
    unawaited(_items.load());
  }

  @override
  void dispose() {
    _scroll.dispose();
    unawaited(_items.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hideRead =
        widget.canHideRead &&
        context.select<SettingsCubit, bool>(
          (settings) => settings.state.hideRead,
        );
    final interactions = context.watch<InteractionsCubit>().state;
    return ScrollsToTopOnReselect(
      controller: _scroll,
      isActive: widget.isActive,
      onAlreadyAtTop: _items.load,
      child: BlocProvider.value(
        value: _items,
        child: PagedView<T>(
          controller: _scroll,
          header: widget.header,
          where: (item) {
            final post = widget.postOf(item);
            return !interactions.isHidden(post.id) &&
                !(hideRead &&
                    interactions.isRead(post.id, original: post.isRead));
          },
          emptyIcon: widget.emptyIcon,
          emptyTitle: hideRead ? context.l10n.feedAllRead : widget.emptyTitle,
          emptyMessage: widget.emptyMessage,
          emptyAction: widget.emptyAction,
          itemBuilder: (_, item) => widget.itemBuilder(item),
        ),
      ),
    );
  }
}

class _FeedBar extends StatelessWidget {
  const _FeedBar({
    required this.feeds,
    required this.selected,
    required this.period,
    required this.onSelected,
    required this.onPeriodChanged,
  });

  final List<HomeFeed> feeds;
  final HomeFeed selected;
  final TopPeriod period;
  final ValueChanged<HomeFeed> onSelected;
  final ValueChanged<TopPeriod> onPeriodChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SliverAppBar(
      floating: true,
      snap: true,
      titleSpacing: AppSpacing.lg,
      title: Row(
        children: [
          const CompassMark(size: 24),
          const SizedBox(width: AppSpacing.sm),
          Text(l10n.appTitle),
        ],
      ),
      actions: [
        IconButton(
          tooltip: l10n.searchTooltip,
          icon: const Icon(Icons.search_rounded),
          onPressed: () => context.push('/search'),
        ),
        IconButton(
          tooltip: l10n.feedOptions,
          icon: const Icon(Icons.tune_rounded),
          onPressed: () => context.push('/settings/feed'),
        ),
      ],
      bottom: PreferredSize(
        preferredSize: Size.fromHeight(ChoiceBar.heightOf(context)),
        child: ChoiceBar(
          options: feeds,
          selected: selected,
          label: (feed) => Text(switch (feed) {
            HomeFeed.recommended => l10n.feedForYou,
            HomeFeed.following => l10n.following,
            HomeFeed.frontpage => l10n.feedFrontpage,
            HomeFeed.latest => l10n.postsTabLatest,
            HomeFeed.curated => l10n.postsTabCurated,
            HomeFeed.top =>
              selected == HomeFeed.top
                  ? l10n.feedTopOf(periodLabel(l10n, period))
                  : l10n.postsTabTop,
          }),
          onSelected: (feed) => feed == selected && feed == HomeFeed.top
              ? _choosePeriod(context)
              : onSelected(feed),
        ),
      ),
    );
  }

  void _choosePeriod(BuildContext context) => unawaited(
    showActionSheet(
      context,
      actions: [
        for (final option in TopPeriod.values)
          SheetAction(
            icon: option == period
                ? Icons.radio_button_checked_rounded
                : Icons.radio_button_off_rounded,
            label: periodLabel(context.l10n, option),
            onSelected: () => onPeriodChanged(option),
          ),
      ],
    ),
  );
}

String periodLabel(AppLocalizations l10n, TopPeriod period) => switch (period) {
  TopPeriod.day => l10n.periodDay,
  TopPeriod.week => l10n.periodWeek,
  TopPeriod.month => l10n.periodMonth,
  TopPeriod.quarter => l10n.periodQuarter,
  TopPeriod.year => l10n.periodYear,
  TopPeriod.allTime => l10n.periodAllTime,
};
