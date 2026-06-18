import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/post/cubit/comments_cubit.dart';
import 'package:lesswrong_app/post/cubit/comments_state.dart';
import 'package:lesswrong_app/post/cubit/post_cubit.dart';
import 'package:lesswrong_app/post/cubit/post_state.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';
import 'package:url_launcher/url_launcher.dart';

class PostPage extends StatelessWidget {
  const PostPage({required this.postId, super.key});

  final String postId;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) {
            final cubit = PostCubit(repository: getIt<PostRepository>());
            unawaited(cubit.fetchPost(postId));
            return cubit;
          },
        ),
        BlocProvider(
          create: (_) {
            final cubit = CommentsCubit(repository: getIt<PostRepository>());
            unawaited(cubit.fetchComments(postId));
            return cubit;
          },
        ),
      ],
      child: PostView(postId: postId),
    );
  }
}

class PostView extends StatelessWidget {
  const PostView({required this.postId, super.key});

  final String postId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: BlocBuilder<PostCubit, PostState>(
        builder: (context, state) {
          return switch (state.status) {
            PostStatus.initial || PostStatus.loading => const Center(
                child: CircularProgressIndicator(),
              ),
            PostStatus.failure => Center(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Error: ${state.error}',
                    style: const TextStyle(color: Colors.red),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            PostStatus.success => _PostWithComments(
                post: state.post!,
                postId: postId,
              ),
          };
        },
      ),
    );
  }
}

class _PostWithComments extends StatelessWidget {
  const _PostWithComments({required this.post, required this.postId});

  final LessWrongPost post;
  final String postId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(post.title, style: theme.textTheme.headlineMedium),
          const SizedBox(height: 8),
          Text(
            'by ${post.authorName}',
            style: const TextStyle(
              fontFamily: 'ETBookRoman',
              fontSize: 15,
              color: Color(0xFF727272),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _Stat(label: '${post.baseScore}', caption: 'karma'),
              const SizedBox(width: 20),
              _Stat(label: '${post.voteCount}', caption: 'votes'),
              const SizedBox(width: 20),
              _Stat(label: '${post.commentCount}', caption: 'comments'),
              const SizedBox(width: 20),
              _Stat(label: '${post.wordCount}', caption: 'words'),
            ],
          ),
          const Divider(height: 32),
          Html(
            data: post.htmlContent,
            onLinkTap: (url, _, _) async {
              if (url != null) {
                final uri = Uri.tryParse(url);
                if (uri != null) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              }
            },
            style: {
              'body': Style(
                fontFamily: 'ETBookRoman',
                fontSize: FontSize(17),
                lineHeight: const LineHeight(1.7),
                color: const Color(0xFF333333),
              ),
              'a': Style(
                color: const Color(0xFF588F27),
                textDecoration: TextDecoration.none,
              ),
              'blockquote': Style(
                border: const Border(
                  left: BorderSide(
                    color: Color(0xFFE0E0E0),
                    width: 3,
                  ),
                ),
                padding: HtmlPaddings.only(left: 16),
                margin: Margins.symmetric(vertical: 8),
                fontStyle: FontStyle.italic,
                color: const Color(0xFF555555),
              ),
              'h1': Style(
                fontFamily: 'ETBookRoman',
                color: Colors.black,
              ),
              'h2': Style(
                fontFamily: 'ETBookRoman',
                color: Colors.black,
              ),
              'h3': Style(
                fontFamily: 'ETBookRoman',
                color: Colors.black,
              ),
            },
          ),
          const SizedBox(height: 24),
          const Divider(),
          const SizedBox(height: 8),
          Text(
            'Comments',
            style: theme.textTheme.headlineMedium?.copyWith(fontSize: 22),
          ),
          const SizedBox(height: 16),
          _CommentsSection(postId: postId),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

class _CommentsSection extends StatelessWidget {
  const _CommentsSection({required this.postId});

  final String postId;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CommentsCubit, CommentsState>(
      builder: (context, state) {
        if (state.status == CommentsStatus.initial ||
            (state.status == CommentsStatus.loading &&
                state.comments.isEmpty)) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        if (state.status == CommentsStatus.failure &&
            state.comments.isEmpty) {
          return Text(
            'Failed to load comments: ${state.error}',
            style: const TextStyle(color: Colors.red),
          );
        }

        if (state.comments.isEmpty) {
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'No comments yet.',
              style: TextStyle(
                fontFamily: 'ETBookRoman',
                color: Color(0xFF727272),
              ),
            ),
          );
        }

        return Column(
          children: [
            ...state.comments.map(
              (comment) => _CommentCard(comment: comment),
            ),
            if (state.hasMore)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: state.isLoadingMore
                    ? const Center(child: CircularProgressIndicator())
                    : SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.black,
                            side: const BorderSide(color: Color(0xFFE0E0E0)),
                          ),
                          onPressed: () => unawaited(
                            context
                                .read<CommentsCubit>()
                                .fetchMore(postId),
                          ),
                          child: Text(
                            'Load more comments '
                            '(${state.comments.length}/${state.totalCount})',
                          ),
                        ),
                      ),
              ),
          ],
        );
      },
    );
  }
}

class _CommentCard extends StatelessWidget {
  const _CommentCard({required this.comment});

  final LessWrongComment comment;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: EdgeInsets.only(
        bottom: 12,
        left: comment.isTopLevel ? 0 : 16,
      ),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border(
          left: BorderSide(
            color: comment.isTopLevel
                ? const Color(0xFF588F27)
                : const Color(0xFFE0E0E0),
            width: 2,
          ),
        ),
        color: const Color(0xFFFAFAFA),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                comment.authorName,
                style: const TextStyle(
                  fontFamily: 'ETBookRoman',
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${comment.baseScore} karma',
                style: const TextStyle(
                  fontFamily: 'ETBookRoman',
                  fontSize: 12,
                  color: Color(0xFF727272),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                _formatDate(comment.postedAt),
                style: const TextStyle(
                  fontFamily: 'ETBookRoman',
                  fontSize: 12,
                  color: Color(0xFF999999),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Html(
            data: comment.htmlContent,
            onLinkTap: (url, _, _) async {
              if (url != null) {
                final uri = Uri.tryParse(url);
                if (uri != null) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
              }
            },
            style: {
              'body': Style(
                fontFamily: 'ETBookRoman',
                fontSize: FontSize(15),
                lineHeight: const LineHeight(1.5),
                color: const Color(0xFF333333),
                margin: Margins.zero,
                padding: HtmlPaddings.zero,
              ),
              'a': Style(
                color: const Color(0xFF588F27),
                textDecoration: TextDecoration.none,
              ),
              'blockquote': Style(
                border: const Border(
                  left: BorderSide(
                    color: Color(0xFFE0E0E0),
                    width: 2,
                  ),
                ),
                padding: HtmlPaddings.only(left: 12),
                margin: Margins.symmetric(vertical: 4),
                fontStyle: FontStyle.italic,
                color: const Color(0xFF555555),
              ),
            },
          ),
        ],
      ),
    );
  }

  String _formatDate(String isoDate) {
    final date = DateTime.tryParse(isoDate);
    if (date == null) return '';
    final diff = DateTime.now().difference(date);
    if (diff.inDays > 365) return '${diff.inDays ~/ 365}y ago';
    if (diff.inDays > 30) return '${diff.inDays ~/ 30}mo ago';
    if (diff.inDays > 0) return '${diff.inDays}d ago';
    if (diff.inHours > 0) return '${diff.inHours}h ago';
    return '${diff.inMinutes}m ago';
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.caption});

  final String label;
  final String caption;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'ETBookRoman',
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.black,
          ),
        ),
        Text(
          caption,
          style: const TextStyle(
            fontFamily: 'ETBookRoman',
            fontSize: 12,
            color: Color(0xFF727272),
          ),
        ),
      ],
    );
  }
}
