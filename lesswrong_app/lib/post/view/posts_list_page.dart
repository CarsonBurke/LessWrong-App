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
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () async {
              await showSearch<void>(
                context: context,
                delegate: _PostSearchDelegate(
                  cubit: context.read<PostsListCubit>(),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.filter_list),
            onPressed: () => _showFilterSheet(context),
          ),
        ],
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

          final posts = state.filteredPosts;

          if (posts.isEmpty && state.posts.isNotEmpty) {
            return Center(
              child: Text(
                'No posts with ${state.minComments}+ comments',
                style: const TextStyle(
                  fontFamily: 'ETBookRoman',
                  color: Color(0xFF727272),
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
            child: Column(
              children: [
                if (state.searchQuery.isNotEmpty || state.minComments > 0)
                  _ActiveFiltersBar(state: state),
                Expanded(
                  child: ListView.separated(
                    addAutomaticKeepAlives: false,
                    itemCount: posts.length + (state.hasMore ? 1 : 0),
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      if (index >= posts.length) {
                        return const Padding(
                          padding: EdgeInsets.all(16),
                          child: Center(child: CircularProgressIndicator()),
                        );
                      }
                      final post = posts[index];
                      return _PostListTile(post: post);
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showFilterSheet(BuildContext context) async {
    final cubit = context.read<PostsListCubit>();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => _CommentFilterSheet(cubit: cubit),
    );
  }
}

class _ActiveFiltersBar extends StatelessWidget {
  const _ActiveFiltersBar({required this.state});

  final PostsListState state;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFF5F5F5),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          if (state.searchQuery.isNotEmpty)
            Flexible(
              child: Chip(
                label: Text('Search: ${state.searchQuery}'),
                onDeleted: () async {
                  await context.read<PostsListCubit>().search('');
                },
                deleteIcon: const Icon(Icons.close, size: 16),
              ),
            ),
          if (state.searchQuery.isNotEmpty && state.minComments > 0)
            const SizedBox(width: 8),
          if (state.minComments > 0)
            Chip(
              label: Text('${state.minComments}+ comments'),
              onDeleted: () {
                context.read<PostsListCubit>().setMinComments(0);
              },
              deleteIcon: const Icon(Icons.close, size: 16),
            ),
        ],
      ),
    );
  }
}

class _CommentFilterSheet extends StatefulWidget {
  const _CommentFilterSheet({required this.cubit});

  final PostsListCubit cubit;

  @override
  State<_CommentFilterSheet> createState() => _CommentFilterSheetState();
}

class _CommentFilterSheetState extends State<_CommentFilterSheet> {
  late double _value;

  static const _options = [0, 5, 10, 25, 50, 100, 200];

  @override
  void initState() {
    super.initState();
    final current = widget.cubit.state.minComments;
    _value = _options.indexOf(current).clamp(0, _options.length - 1).toDouble();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Minimum comments',
            style: TextStyle(
              fontFamily: 'ETBookRoman',
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '${_options[_value.round()]}+ comments',
            style: const TextStyle(
              fontFamily: 'ETBookRoman',
              fontSize: 16,
              color: Color(0xFF588F27),
            ),
          ),
          Slider(
            value: _value,
            max: (_options.length - 1).toDouble(),
            divisions: _options.length - 1,
            activeColor: const Color(0xFF588F27),
            onChanged: (v) => setState(() => _value = v),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.black,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                widget.cubit.setMinComments(_options[_value.round()]);
                Navigator.pop(context);
              },
              child: const Text('Apply'),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

class _PostSearchDelegate extends SearchDelegate<void> {
  _PostSearchDelegate({required this.cubit});

  final PostsListCubit cubit;

  @override
  String get searchFieldLabel => 'Search LessWrong...';

  @override
  ThemeData appBarTheme(BuildContext context) {
    return Theme.of(context).copyWith(
      inputDecorationTheme: const InputDecorationTheme(
        border: InputBorder.none,
        hintStyle: TextStyle(
          fontFamily: 'ETBookRoman',
          color: Color(0xFF999999),
        ),
      ),
    );
  }

  @override
  List<Widget>? buildActions(BuildContext context) {
    return [
      if (query.isNotEmpty)
        IconButton(
          icon: const Icon(Icons.clear),
          onPressed: () => query = '',
        ),
    ];
  }

  @override
  Widget? buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () => close(context, null),
    );
  }

  @override
  Widget buildResults(BuildContext context) {
    unawaited(cubit.search(query));
    close(context, null);
    return const SizedBox.shrink();
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    if (query.isEmpty) {
      return const Center(
        child: Text(
          'Search for posts by title or content',
          style: TextStyle(
            fontFamily: 'ETBookRoman',
            color: Color(0xFF999999),
          ),
        ),
      );
    }
    return ListTile(
      leading: const Icon(Icons.search),
      title: Text('Search for "$query"'),
      onTap: () {
        unawaited(cubit.search(query));
        close(context, null);
      },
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
