import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/app_empty_view.dart';
import 'package:lesswrong_app/widgets/app_error_view.dart';
import 'package:lesswrong_app/widgets/loading_footer.dart';
import 'package:lesswrong_app/widgets/readable_width.dart';
import 'package:lesswrong_app/widgets/refresh_view.dart';
import 'package:lesswrong_app/widgets/skeleton.dart';
import 'package:lesswrong_app/widgets/sliver_steady_box.dart';
import 'package:lesswrong_app/widgets/stale_notice.dart';
import 'package:material_ui/material_ui.dart';

/// A scrolling list driven by the nearest [PagedCubit] of [T], with pull to
/// refresh, endless loading, and loading, empty, offline and error states.
class PagedView<T> extends StatelessWidget {
  const PagedView({
    required this.itemBuilder,
    this.header = const [],
    this.controller,
    this.emptyTitle,
    this.emptyMessage,
    this.emptyIcon = Icons.article_outlined,
    this.emptyAction,
    this.where,
    this.hasDividers = true,
    this.keyboardDismissBehavior = ScrollViewKeyboardDismissBehavior.manual,
    super.key,
  });

  final Widget Function(BuildContext context, T item) itemBuilder;

  /// Slivers above the list.
  final List<Widget> header;
  final ScrollController? controller;
  final String? emptyTitle;
  final String? emptyMessage;
  final IconData emptyIcon;
  final Widget? emptyAction;

  /// Leaves out items the reader does not want to see. More pages are fetched
  /// to make up for them.
  final bool Function(T item)? where;
  final bool hasDividers;
  final ScrollViewKeyboardDismissBehavior keyboardDismissBehavior;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PagedCubit<T>>();
    return RefreshView(
      onRefresh: cubit.load,
      child: CustomScrollView(
        controller: controller,
        scrollCacheExtent: const ScrollCacheExtent.pixels(800),
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: keyboardDismissBehavior,
        slivers: [
          ...header,
          SliverReadableWidth(
            sliver: PagedSliver<T>(
              itemBuilder: itemBuilder,
              emptyTitle: emptyTitle,
              emptyMessage: emptyMessage,
              emptyIcon: emptyIcon,
              emptyAction: emptyAction,
              where: where,
              hasDividers: hasDividers,
            ),
          ),
        ],
      ),
    );
  }
}

/// The list part of a [PagedView], for pages with their own scroll view.
class PagedSliver<T> extends StatelessWidget {
  const PagedSliver({
    required this.itemBuilder,
    this.emptyTitle,
    this.emptyMessage,
    this.emptyIcon = Icons.article_outlined,
    this.emptyAction,
    this.where,
    this.hasDividers = true,
    this.isInline = false,
    super.key,
  });

  final Widget Function(BuildContext context, T item) itemBuilder;
  final String? emptyTitle;
  final String? emptyMessage;
  final IconData emptyIcon;
  final Widget? emptyAction;
  final bool Function(T item)? where;
  final bool hasDividers;

  /// Whether more follows on the page, so that being empty should take up a
  /// line rather than the screen.
  final bool isInline;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PagedCubit<T>>();
    return BlocBuilder<PagedCubit<T>, PagedState<T>>(
      builder: (context, state) {
        final where = this.where;
        final items = where == null
            ? state.items
            : state.items.where(where).toList();
        final error = state.error;

        if (state.items.isEmpty) {
          if (error != null) {
            if (isInline) {
              return SliverToBoxAdapter(
                child: StaleNotice(error: error, onRetry: cubit.load),
              );
            }
            return SliverFillRemaining(
              hasScrollBody: false,
              child: AppErrorView(error: error, onRetry: cubit.load),
            );
          }
          if (state.isLoading || state.hasMore) {
            return SliverToBoxAdapter(
              child: SkeletonList(itemCount: isInline ? 2 : 8),
            );
          }
        }
        if (items.isEmpty && !state.hasMore) {
          if (isInline) {
            return SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: Text(
                  emptyTitle ?? context.l10n.postsEmptyTitle,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            );
          }
          return SliverFillRemaining(
            hasScrollBody: false,
            child: AppEmptyView(
              icon: emptyIcon,
              title: emptyTitle ?? context.l10n.postsEmptyTitle,
              message: emptyMessage,
              action: emptyAction,
            ),
          );
        }

        return SliverMainAxisGroup(
          slivers: [
            SliverSteadyBox(
              child: error == null
                  ? null
                  : StaleNotice(
                      error: error,
                      cachedAt: state.cachedAt,
                      onRetry: cubit.load,
                      onReconnect: cubit.resume,
                    ),
            ),
            SliverList.builder(
              itemCount: items.length + 1,
              itemBuilder: (context, index) {
                if (index == items.length) {
                  return isInline && !state.hasMore
                      ? const SizedBox.shrink()
                      : _Footer<T>(state);
                }
                final child = itemBuilder(context, items[index]);
                if (!hasDividers || index == 0) return child;
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Divider(
                      indent: AppSpacing.lg,
                      endIndent: AppSpacing.lg,
                    ),
                    child,
                  ],
                );
              },
            ),
          ],
        );
      },
    );
  }
}

/// The last row. Being built at all means the reader is near the end, so it
/// asks for the next page.
class _Footer<T> extends StatelessWidget {
  const _Footer(this.state);

  final PagedState<T> state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PagedCubit<T>>();
    final error = state.moreError;
    final bottom = MediaQuery.paddingOf(context).bottom + AppSpacing.xxl;
    if (error != null) {
      return Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.lg,
          AppSpacing.lg,
          bottom,
        ),
        child: Column(
          children: [
            Text(
              error.localizedMessage(context.l10n),
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            TextButton(
              onPressed: cubit.loadMore,
              child: Text(context.l10n.retry),
            ),
          ],
        ),
      );
    }
    // While the top of the list cannot be refreshed, neither will the rest be.
    if (!state.hasMore || state.error != null) return SizedBox(height: bottom);
    if (!state.isLoading && !state.isLoadingMore) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!cubit.isClosed) cubit.loadMore().ignore();
      });
    }
    return const LoadingFooter();
  }
}
