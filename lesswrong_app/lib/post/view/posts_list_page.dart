import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/post/cubit/posts_list_cubit.dart';
import 'package:lesswrong_app/post/cubit/posts_list_state.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';
import 'package:lesswrong_app/post/view/post_page.dart';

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

class PostsListView extends StatelessWidget {
  const PostsListView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: SvgPicture.asset(
          'assets/images/lesswrong_logo.svg',
          height: 24,
        ),
        centerTitle: false,
      ),
      body: BlocBuilder<PostsListCubit, PostsListState>(
        builder: (context, state) {
          if (state.status == PostsListStatus.initial ||
              (state.status == PostsListStatus.loading &&
                  state.posts.isEmpty)) {
            return const Center(child: CircularProgressIndicator());
          }

          if (state.status == PostsListStatus.failure &&
              state.posts.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Error: ${state.error}',
                      style: const TextStyle(color: Colors.red),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () =>
                          context.read<PostsListCubit>().fetchPosts(),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }

          return NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification is ScrollEndNotification &&
                  notification.metrics.extentAfter < 200 &&
                  state.hasMore &&
                  !state.isLoadingMore) {
                unawaited(context.read<PostsListCubit>().fetchMore());
              }
              return false;
            },
            child: ListView.separated(
              itemCount: state.posts.length + (state.hasMore ? 1 : 0),
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, index) {
                if (index >= state.posts.length) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                final post = state.posts[index];
                return _PostListTile(post: post);
              },
            ),
          );
        },
      ),
    );
  }
}

class _PostListTile extends StatelessWidget {
  const _PostListTile({required this.post});

  final LessWrongPost post;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(
        post.title,
        style: const TextStyle(
          fontFamily: 'ETBookRoman',
          fontSize: 16,
          fontWeight: FontWeight.w500,
          color: Colors.black,
        ),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          '${post.authorName}  ·  ${post.baseScore} karma  '
          '·  ${post.commentCount} comments',
          style: const TextStyle(
            fontFamily: 'ETBookRoman',
            fontSize: 13,
            color: Color(0xFF727272),
          ),
        ),
      ),
      onTap: () async {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => PostPage(postId: post.id),
          ),
        );
      },
    );
  }
}
