import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/post/cubit/comments_cubit.dart';
import 'package:lesswrong_app/post/cubit/comments_state.dart';
import 'package:lesswrong_app/post/cubit/post_cubit.dart';
import 'package:lesswrong_app/post/cubit/post_state.dart';
import 'package:lesswrong_app/post/models/models.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';
import 'package:lesswrong_app/post/widgets/widgets.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

/// Builds enough content ahead of the viewport that HTML parsing and layout
/// do not land on the frame in which a reader reaches a new section.
const _contentCacheExtent = 1200.0;

/// A single post with its comment thread.
class PostPage extends StatelessWidget {
  const PostPage({required this.postId, super.key});

  final String postId;

  /// Route to this page, so callers do not have to know how it is built.
  static Route<void> route({required String postId}) {
    return MaterialPageRoute<void>(
      builder: (_) => PostPage(postId: postId),
      settings: RouteSettings(name: '/posts/$postId'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repository = getIt<PostRepository>();

    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) {
            final cachedPost = repository.cachedPost(postId);
            final cubit = PostCubit(
              repository: repository,
              initialPost: cachedPost,
            );
            if (cachedPost == null) unawaited(cubit.fetchPost(postId));
            return cubit;
          },
        ),
        BlocProvider(
          create: (_) {
            final cubit = CommentsCubit(
              repository: repository,
              postId: postId,
            );
            unawaited(cubit.fetchComments());
            return cubit;
          },
        ),
      ],
      child: PostView(postId: postId),
    );
  }
}

@visibleForTesting
class PostView extends StatelessWidget {
  const PostView({required this.postId, super.key});

  final String postId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(actions: const [_OpenInBrowserButton()]),
      body: BlocBuilder<PostCubit, PostState>(
        builder: (context, state) => switch (state.status) {
          PostStatus.initial || PostStatus.loading => const Center(
            child: BrandedProgressIndicator(),
          ),
          PostStatus.failure => AppErrorView(
            error: state.error!,
            onRetry: () =>
                unawaited(context.read<PostCubit>().fetchPost(postId)),
          ),
          PostStatus.success => _PostContent(post: state.post!),
        },
      ),
    );
  }
}

class _PostContent extends StatelessWidget {
  const _PostContent({required this.post});

  final Post post;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return CustomScrollView(
      scrollCacheExtent: const ScrollCacheExtent.pixels(_contentCacheExtent),
      slivers: [
        SliverToBoxAdapter(
          child: ReadableWidth(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  PostHeader(post: post),
                  const Divider(height: AppSpacing.xxl),
                ],
              ),
            ),
          ),
        ),
        if (post.hasBody)
          PostBodySliver(html: post.htmlContent)
        else
          SliverToBoxAdapter(
            child: ReadableWidth(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  l10n.postEmptyBody,
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ),
          ),
        BlocBuilder<CommentsCubit, CommentsState>(
          builder: (context, state) => CommentsSliver(
            threads: state.threads,
            totalCount: state.totalCount,
            isLoading: state.isInitialLoading,
            isLoadingMore: state.isLoadingMore,
            hasMore: state.hasMore,
            error: state.error,
            onLoadMore: () =>
                unawaited(context.read<CommentsCubit>().fetchMore()),
            onRetry: () =>
                unawaited(context.read<CommentsCubit>().fetchComments()),
          ),
        ),
        const SliverPadding(
          padding: EdgeInsets.only(bottom: AppSpacing.xxl),
        ),
      ],
    );
  }
}

class _OpenInBrowserButton extends StatelessWidget {
  const _OpenInBrowserButton();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PostCubit, PostState>(
      buildWhen: (previous, current) => previous.post != current.post,
      builder: (context, state) {
        final post = state.post;
        if (post == null) return const SizedBox.shrink();

        final l10n = context.l10n;
        final messenger = ScaffoldMessenger.of(context);

        return IconButton(
          icon: const Icon(Icons.open_in_new),
          tooltip: l10n.postOpenInBrowser,
          onPressed: () async {
            final opened = await launchUrl(
              post.permalink,
              mode: LaunchMode.externalApplication,
            );
            if (!opened) {
              messenger
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  SnackBar(content: Text(l10n.postOpenFailed)),
                );
            }
          },
        );
      },
    );
  }
}
