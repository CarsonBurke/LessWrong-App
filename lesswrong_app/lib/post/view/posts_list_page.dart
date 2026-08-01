import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lesswrong_app/app/cubit/theme_cubit.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/post/cubit/posts_list_cubit.dart';
import 'package:lesswrong_app/post/cubit/posts_list_state.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';
import 'package:lesswrong_app/post/view/post_page.dart';
import 'package:lesswrong_app/post/widgets/widgets.dart';
import 'package:lesswrong_app/widgets/widgets.dart';

/// The app's home page: a paginated, searchable and filterable post feed.
class PostsListPage extends StatelessWidget {
  const PostsListPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) {
        final cubit = PostsListCubit(repository: getIt<PostRepository>());
        unawaited(cubit.fetchPosts());
        return cubit;
      },
      child: const PostsListView(),
    );
  }
}

@visibleForTesting
class PostsListView extends StatelessWidget {
  const PostsListView({super.key});

  /// Distance from the bottom at which the next page starts loading.
  static const _prefetchExtent = 400.0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return DefaultTabController(
      length: PostsView.values.length,
      child: Scaffold(
        appBar: AppBar(
          title: const _Logo(),
          actions: const [
            _SearchButton(),
            _FilterButton(),
            _ThemeToggleButton(),
          ],
          bottom: TabBar(
            onTap: (index) => unawaited(
              context.read<PostsListCubit>().setView(PostsView.values[index]),
            ),
            tabs: [
              Tab(text: l10n.postsTabEnriched),
              Tab(text: l10n.postsTabLatest),
              Tab(text: l10n.postsTabCurated),
              Tab(text: l10n.postsTabTop),
            ],
          ),
        ),
        body: BlocConsumer<PostsListCubit, PostsListState>(
          // A failure with posts already on screen is reported in passing
          // rather than replacing the content the reader is looking at.
          listenWhen: (previous, current) =>
              previous.error != current.error &&
              current.error != null &&
              current.posts.isNotEmpty,
          listener: (context, state) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                SnackBar(content: Text(state.error!.localizedMessage(l10n))),
              );
          },
          builder: (context, state) {
            final cubit = context.read<PostsListCubit>();

            if (state.isInitialLoading) {
              return const Center(child: BrandedProgressIndicator());
            }

            if (state.status == PostsListStatus.failure &&
                state.posts.isEmpty) {
              return AppErrorView(
                error: state.error!,
                onRetry: () => unawaited(cubit.fetchPosts()),
              );
            }

            return Column(
              children: [
                if (state.isFiltered)
                  ActiveFiltersBar(
                    searchQuery: state.searchQuery,
                    minComments: state.minComments,
                    onClearSearch: () => unawaited(cubit.clearSearch()),
                    onClearMinComments: () => cubit.setMinComments(0),
                  ),
                Expanded(
                  child: _BrandedRefreshIndicator(
                    onRefresh: cubit.refresh,
                    child: _PostsList(state: state),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BrandedRefreshIndicator extends StatefulWidget {
  const _BrandedRefreshIndicator({
    required this.onRefresh,
    required this.child,
  });

  final RefreshCallback onRefresh;
  final Widget child;

  @override
  State<_BrandedRefreshIndicator> createState() =>
      _BrandedRefreshIndicatorState();
}

class _BrandedRefreshIndicatorState extends State<_BrandedRefreshIndicator> {
  static const _maxContentOffset = 72.0;
  static const _pullDistanceForMaxOffset = 180.0;
  static const _contentCurve = Cubic(0.22, 1, 0.36, 1);

  RefreshIndicatorStatus? _status;
  double _pullDistance = 0;
  double _contentOffset = 0;

  bool get _isVisible => switch (_status) {
    RefreshIndicatorStatus.drag ||
    RefreshIndicatorStatus.armed ||
    RefreshIndicatorStatus.snap ||
    RefreshIndicatorStatus.refresh => true,
    _ => false,
  };

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0 || notification is! OverscrollNotification) {
      return false;
    }

    final dragDelta = notification.dragDetails?.delta.dy;
    if (dragDelta == null) return false;

    final pullDistance = (_pullDistance + dragDelta).clamp(
      0.0,
      _pullDistanceForMaxOffset,
    );
    final progress = pullDistance / _pullDistanceForMaxOffset;
    final contentOffset = _contentCurve.transform(progress) * _maxContentOffset;
    if (contentOffset != _contentOffset) {
      setState(() {
        _pullDistance = pullDistance;
        _contentOffset = contentOffset;
      });
    }
    return false;
  }

  void _handleStatusChange(RefreshIndicatorStatus? status) {
    if (status == _status) return;
    setState(() {
      _status = status;
      switch (status) {
        case RefreshIndicatorStatus.snap:
        case RefreshIndicatorStatus.refresh:
          _contentOffset = _maxContentOffset;
        case RefreshIndicatorStatus.done:
        case RefreshIndicatorStatus.canceled:
        case null:
          _pullDistance = 0;
          _contentOffset = 0;
        case RefreshIndicatorStatus.drag:
        case RefreshIndicatorStatus.armed:
          break;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        RefreshIndicator.noSpinner(
          onRefresh: widget.onRefresh,
          onStatusChange: _handleStatusChange,
          child: NotificationListener<ScrollNotification>(
            onNotification: _handleScrollNotification,
            child: AnimatedPadding(
              key: const ValueKey('refresh-content-displacement'),
              duration:
                  _status == RefreshIndicatorStatus.drag ||
                      _status == RefreshIndicatorStatus.armed
                  ? Duration.zero
                  : const Duration(milliseconds: 280),
              curve: _contentCurve,
              padding: EdgeInsets.only(top: _contentOffset),
              child: widget.child,
            ),
          ),
        ),
        IgnorePointer(
          child: Align(
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: _isVisible
                  ? const Padding(
                      key: ValueKey(true),
                      padding: EdgeInsets.only(top: 12),
                      child: BrandedProgressIndicator(size: 38),
                    )
                  : const SizedBox.shrink(key: ValueKey(false)),
            ),
          ),
        ),
      ],
    );
  }
}

class _PostsList extends StatelessWidget {
  const _PostsList({required this.state});

  final PostsListState state;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<PostsListCubit>();
    final posts = state.filteredPosts;

    if (posts.isEmpty) {
      return _ScrollableCentre(
        child: state.isFiltered
            ? AppEmptyView(
                icon: Icons.filter_list_off,
                title: state.isSearching && state.posts.isEmpty
                    ? l10n.searchEmptyTitle
                    : l10n.postsFilteredEmptyTitle,
                message: state.isSearching && state.posts.isEmpty
                    ? l10n.searchEmptySubtitle(state.searchQuery)
                    : l10n.postsFilteredEmptySubtitle,
                // The comment filter runs client-side, so more matches may
                // simply not have been fetched yet.
                action: state.hasMore
                    ? OutlinedButton(
                        onPressed: () => unawaited(cubit.fetchMore()),
                        child: Text(l10n.postsLoadMore),
                      )
                    : null,
              )
            : AppEmptyView(
                title: l10n.postsEmptyTitle,
                message: l10n.postsEmptySubtitle,
              ),
      );
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollUpdateNotification &&
            notification.metrics.extentAfter < PostsListView._prefetchExtent) {
          unawaited(cubit.fetchMore());
        }
        return false;
      },
      child: ReadableWidth(
        child: ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          scrollCacheExtent: const ScrollCacheExtent.pixels(
            PostsListView._prefetchExtent,
          ),
          addAutomaticKeepAlives: false,
          padding: EdgeInsets.zero,
          itemCount: posts.length + (state.isLoadingMore ? 1 : 0),
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) {
            if (index >= posts.length) return const LoadingFooter();
            final post = posts[index];
            return PostListTile(
              key: ValueKey(post.id),
              post: post,
              onTap: () => unawaited(
                Navigator.of(context).push(PostPage.route(postId: post.id)),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Keeps a centred child pull-to-refreshable by making it scrollable.
class _ScrollableCentre extends StatelessWidget {
  const _ScrollableCentre({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: child,
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo();

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      label: context.l10n.appTitle,
      child: SvgPicture.asset(
        isDark
            ? 'assets/images/lesswrong_logo_dark.svg'
            : 'assets/images/lesswrong_logo.svg',
        height: 24,
      ),
    );
  }
}

class _SearchButton extends StatelessWidget {
  const _SearchButton();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return IconButton(
      icon: const Icon(Icons.search),
      tooltip: l10n.searchTooltip,
      onPressed: () async {
        final cubit = context.read<PostsListCubit>();
        final query = await showSearch<String?>(
          context: context,
          delegate: PostSearchDelegate(l10n: l10n),
          query: cubit.state.searchQuery,
        );
        if (query != null) await cubit.search(query.trim());
      },
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PostsListCubit, PostsListState>(
      buildWhen: (previous, current) =>
          previous.minComments != current.minComments,
      builder: (context, state) {
        return IconButton(
          icon: Icon(
            state.minComments > 0 ? Icons.filter_list_alt : Icons.filter_list,
          ),
          color: state.minComments > 0
              ? Theme.of(context).colorScheme.primary
              : null,
          tooltip: context.l10n.filterTooltip,
          onPressed: () async {
            final cubit = context.read<PostsListCubit>();
            final selected = await CommentFilterSheet.show(
              context,
              initialValue: state.minComments,
            );
            if (selected != null) cubit.setMinComments(selected);
          },
        );
      },
    );
  }
}

class _ThemeToggleButton extends StatelessWidget {
  const _ThemeToggleButton();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    return BlocBuilder<ThemeCubit, ThemeMode>(
      builder: (context, mode) {
        final (icon, tooltip) = switch (mode) {
          ThemeMode.system => (
            Icons.brightness_auto,
            l10n.themeTooltipSystem,
          ),
          ThemeMode.light => (Icons.light_mode, l10n.themeTooltipLight),
          ThemeMode.dark => (Icons.dark_mode, l10n.themeTooltipDark),
        };

        return IconButton(
          icon: Icon(icon),
          tooltip: tooltip,
          onPressed: context.read<ThemeCubit>().toggle,
        );
      },
    );
  }
}
