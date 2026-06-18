import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html_parser;
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/post/cubit/comments_cubit.dart';
import 'package:lesswrong_app/post/cubit/comments_state.dart';
import 'package:lesswrong_app/post/cubit/post_cubit.dart';
import 'package:lesswrong_app/post/cubit/post_state.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';
import 'package:url_launcher/url_launcher.dart';

const _fontFamily = 'ETBookRoman';
const _bodyColor = Color(0xFF333333);
const _mutedColor = Color(0xFF727272);
const _accentColor = Color(0xFF588F27);
const _borderColor = Color(0xFFE0E0E0);

Map<String, Style> _htmlStyle({
  double fontSize = 17,
  double lineHeight = 1.7,
}) {
  return {
    'body': Style(
      fontFamily: _fontFamily,
      fontSize: FontSize(fontSize),
      lineHeight: LineHeight(lineHeight),
      color: _bodyColor,
      margin: Margins.zero,
      padding: HtmlPaddings.zero,
    ),
    'a': Style(
      color: _accentColor,
      textDecoration: TextDecoration.none,
    ),
    'blockquote': Style(
      border: const Border(
        left: BorderSide(color: _borderColor, width: 3),
      ),
      padding: HtmlPaddings.only(left: 16),
      margin: Margins.symmetric(vertical: 8),
      fontStyle: FontStyle.italic,
      color: const Color(0xFF555555),
    ),
    'h1': Style(fontFamily: _fontFamily, color: Colors.black),
    'h2': Style(fontFamily: _fontFamily, color: Colors.black),
    'h3': Style(fontFamily: _fontFamily, color: Colors.black),
  };
}

Future<void> _onLinkTap(String? url, _, _) async {
  if (url != null) {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }
}

List<String> _splitHtml(String html) {
  final doc = html_parser.parseFragment(html);
  final chunks = <String>[];
  final buffer = StringBuffer();
  var count = 0;
  const batchSize = 3;

  for (final node in doc.nodes) {
    if (node is dom.Element) {
      buffer.write(node.outerHtml);
    } else {
      buffer.write(node.text ?? '');
    }
    count++;
    if (count >= batchSize) {
      chunks.add(buffer.toString());
      buffer.clear();
      count = 0;
    }
  }
  if (buffer.isNotEmpty) {
    chunks.add(buffer.toString());
  }
  return chunks;
}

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
            final cubit =
                CommentsCubit(repository: getIt<PostRepository>());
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

class _PostWithComments extends StatefulWidget {
  const _PostWithComments({required this.post, required this.postId});

  final LessWrongPost post;
  final String postId;

  @override
  State<_PostWithComments> createState() => _PostWithCommentsState();
}

class _PostWithCommentsState extends State<_PostWithComments> {
  late final List<String> _htmlChunks;

  @override
  void initState() {
    super.initState();
    _htmlChunks = _splitHtml(widget.post.htmlContent);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocBuilder<CommentsCubit, CommentsState>(
      builder: (context, commentsState) {
        final commentCount = commentsState.comments.length;
        final totalCommentSliver = commentCount +
            (commentsState.hasMore ? 1 : 0) +
            (commentsState.status == CommentsStatus.loading &&
                    commentsState.comments.isEmpty
                ? 1
                : 0);

        return CustomScrollView(
          slivers: [
            // Post header
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.post.title,
                      style: theme.textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'by ${widget.post.authorName}',
                      style: const TextStyle(
                        fontFamily: _fontFamily,
                        fontSize: 15,
                        color: _mutedColor,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _Stat(
                          label: '${widget.post.baseScore}',
                          caption: 'karma',
                        ),
                        const SizedBox(width: 20),
                        _Stat(
                          label: '${widget.post.voteCount}',
                          caption: 'votes',
                        ),
                        const SizedBox(width: 20),
                        _Stat(
                          label: '${widget.post.commentCount}',
                          caption: 'comments',
                        ),
                        const SizedBox(width: 20),
                        _Stat(
                          label: '${widget.post.wordCount}',
                          caption: 'words',
                        ),
                      ],
                    ),
                    const Divider(height: 32),
                  ],
                ),
              ),
            ),

            // Post body — lazily rendered chunks
            SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  return RepaintBoundary(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                      ),
                      child: Html(
                        data: _htmlChunks[index],
                        onLinkTap: _onLinkTap,
                        style: _htmlStyle(),
                      ),
                    ),
                  );
                },
                childCount: _htmlChunks.length,
              ),
            ),

            // Comments header
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 24),
                    const Divider(),
                    const SizedBox(height: 8),
                    Text(
                      'Comments',
                      style: theme.textTheme.headlineMedium
                          ?.copyWith(fontSize: 22),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),

            // Comments list
            if (commentsState.comments.isEmpty &&
                commentsState.status != CommentsStatus.loading)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'No comments yet.',
                    style: TextStyle(
                      fontFamily: _fontFamily,
                      color: _mutedColor,
                    ),
                  ),
                ),
              )
            else
              SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    if (index < commentCount) {
                      return RepaintBoundary(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                          ),
                          child: _CommentCard(
                            comment: commentsState.comments[index],
                          ),
                        ),
                      );
                    }
                    if (commentsState.status ==
                        CommentsStatus.loading) {
                      return const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(
                          child: CircularProgressIndicator(),
                        ),
                      );
                    }
                    if (commentsState.hasMore) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 16,
                        ),
                        child: SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.black,
                              side: const BorderSide(
                                color: _borderColor,
                              ),
                            ),
                            onPressed: () => unawaited(
                              context
                                  .read<CommentsCubit>()
                                  .fetchMore(widget.postId),
                            ),
                            child: Text(
                              'Load more comments '
                              '($commentCount'
                              '/${commentsState.totalCount})',
                            ),
                          ),
                        ),
                      );
                    }
                    return null;
                  },
                  childCount: totalCommentSliver,
                ),
              ),

            const SliverPadding(padding: EdgeInsets.only(bottom: 32)),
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
            color:
                comment.isTopLevel ? _accentColor : _borderColor,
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
                  fontFamily: _fontFamily,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '${comment.baseScore} karma',
                style: const TextStyle(
                  fontFamily: _fontFamily,
                  fontSize: 12,
                  color: _mutedColor,
                ),
              ),
              const SizedBox(width: 12),
              Text(
                _formatDate(comment.postedAt),
                style: const TextStyle(
                  fontFamily: _fontFamily,
                  fontSize: 12,
                  color: Color(0xFF999999),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Html(
            data: comment.htmlContent,
            onLinkTap: _onLinkTap,
            style: _htmlStyle(fontSize: 15, lineHeight: 1.5),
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
            fontFamily: _fontFamily,
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: Colors.black,
          ),
        ),
        Text(
          caption,
          style: const TextStyle(
            fontFamily: _fontFamily,
            fontSize: 12,
            color: _mutedColor,
          ),
        ),
      ],
    );
  }
}
