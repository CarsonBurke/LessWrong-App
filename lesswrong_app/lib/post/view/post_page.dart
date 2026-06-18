import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_html/flutter_html.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/post/cubit/post_cubit.dart';
import 'package:lesswrong_app/post/cubit/post_state.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';
import 'package:url_launcher/url_launcher.dart';

class PostPage extends StatelessWidget {
  const PostPage({required this.postId, super.key});

  final String postId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) {
        final cubit = PostCubit(repository: getIt<PostRepository>());
        unawaited(cubit.fetchPost(postId));
        return cubit;
      },
      child: const PostView(),
    );
  }
}

class PostView extends StatelessWidget {
  const PostView({super.key});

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
            PostStatus.success => _PostContent(post: state.post!),
          };
        },
      ),
    );
  }
}

class _PostContent extends StatelessWidget {
  const _PostContent({required this.post});

  final LessWrongPost post;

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
          const SizedBox(height: 32),
        ],
      ),
    );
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
