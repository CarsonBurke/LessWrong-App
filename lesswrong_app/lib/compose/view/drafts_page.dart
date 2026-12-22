import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/compose/comment_composer.dart';
import 'package:lesswrong_app/feed/widgets/feed_sliver.dart';
import 'package:lesswrong_app/feed/widgets/post_tile.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Unfinished writing: drafts of posts on the account, and anything typed
/// but not sent from this device.
class DraftsPage extends StatelessWidget {
  const DraftsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final userId = context.watchAccountId();
    if (userId == null) return const Scaffold();
    return PagedProvider(
      create: () => pagedFeed(PostFeed.drafts(userId)),
      child: const _Drafts(),
    );
  }
}

class _Drafts extends StatefulWidget {
  const _Drafts();

  @override
  State<_Drafts> createState() => _DraftsState();
}

class _DraftsState extends State<_Drafts> {
  late final DraftStore _store = getIt(param1: context.account?.id);
  List<LocalDraft> _local = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_loadLocal());
  }

  Future<void> _loadLocal() async {
    final drafts = await _store.all();
    if (mounted) setState(() => _local = drafts);
  }

  Future<void> _edit(String location) async {
    await context.push(location);
    if (!mounted) return;
    unawaited(_loadLocal());
    unawaited(context.read<PagedCubit<Post>>().load());
  }

  Future<void> _discard(Post post) async {
    final l10n = context.l10n;
    final posts = context.read<PagedCubit<Post>>();
    final isSure = await confirm(
      context,
      title: l10n.draftDiscardTitle,
      message: post.title,
      action: l10n.delete,
    );
    if (!isSure) return;
    try {
      await getIt<PostsRepository>().discardDraft(post.id);
      await _store.discard(DraftKey.post(post.id));
      unawaited(_loadLocal());
      posts.update(
        (items) => items.where((item) => item.id != post.id).toList(),
      );
    } on ApiException catch (error) {
      if (mounted) context.showFailure(error);
    }
  }

  Future<void> _resume(LocalDraft draft) async {
    final location = draft.key.location;
    if (location != null) {
      await _edit(location);
    } else if (draft.key.isQuickTake) {
      await _compose(const ComposeQuickTake());
    } else if (draft.key.commentSubject case final subject?) {
      try {
        final target = await _targetOf(subject);
        if (mounted) await _compose(target);
      } on ApiException catch (error) {
        if (mounted) context.showFailure(error);
      }
    } else {
      await Clipboard.setData(ClipboardData(text: draft.text));
      if (mounted) context.showMessage(context.l10n.textCopied);
    }
  }

  /// What is answered is shown while writing, so it has to be there first.
  static Future<ComposeTarget> _targetOf(CommentDraftSubject subject) async {
    final CommentDraftSubject(:kind, :id) = subject;
    final comments = getIt<CommentsRepository>();
    return switch (kind) {
      CommentDraftKind.comment => ComposeComment(postId: id),
      CommentDraftKind.answer => ComposeComment(postId: id, isAnswer: true),
      CommentDraftKind.topic => ComposeComment(tagId: id),
      CommentDraftKind.reply => ComposeReply(await comments.fetchComment(id)),
      CommentDraftKind.edit => ComposeEdit(await comments.fetchComment(id)),
    };
  }

  Future<void> _compose(ComposeTarget target) async {
    final sent = await showCommentComposer(context, target);
    if (!mounted) return;
    unawaited(_loadLocal());
    if (sent != null) await context.push(sent.location);
  }

  Future<void> _discardLocal(LocalDraft draft) async {
    setState(() => _local = _local.where((item) => item != draft).toList());
    await _store.discard(draft.key);
    if (!mounted) return;
    context.showMessage(
      context.l10n.draftDeleted,
      action: SnackBarAction(
        label: context.l10n.undo,
        onPressed: () async {
          await _store.write(draft.key, draft.text, base: draft.base);
          await _loadLocal();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.drafts)),
      floatingActionButton: FloatingActionButton(
        heroTag: null,
        tooltip: l10n.writePost,
        onPressed: () => _edit('/compose/post'),
        child: const Icon(Icons.edit_rounded),
      ),
      body: PagedView<Post>(
        header: [
          if (_local.isNotEmpty)
            SliverReadableWidth(
              sliver: SliverList.list(
                children: [
                  SectionHeader(l10n.draftsUnsent),
                  for (final draft in _local)
                    _LocalDraftTile(
                      draft,
                      key: ValueKey(draft.key),
                      onTap: () => _resume(draft),
                      onDelete: () => _discardLocal(draft),
                    ),
                  SectionHeader(l10n.draftsPosts),
                ],
              ),
            ),
        ],
        emptyIcon: Icons.edit_note_rounded,
        emptyTitle: l10n.draftsEmpty,
        itemBuilder: (_, post) => InkWell(
          key: ValueKey(post.id),
          onTap: () => _edit('/compose/post?id=${post.id}'),
          onLongPress: () => _discard(post),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              0,
              AppSpacing.md,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PostTitle(post),
                      if (post.excerpt.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.xs),
                          child: Text(
                            post.excerpt,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: l10n.delete,
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () => _discard(post),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LocalDraftTile extends StatelessWidget {
  const _LocalDraftTile(
    this.draft, {
    required this.onTap,
    required this.onDelete,
    super.key,
  });

  final LocalDraft draft;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  String get _summary {
    if (!draft.key.isPost) return draft.text;
    final post = PostDraft.fromLocalJson(
      (jsonDecode(draft.text) as Map).cast<String, dynamic>(),
    );
    return post.title.isEmpty ? post.markdown : post.title;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Dismissible(
      key: ValueKey(draft.key),
      background: ColoredBox(
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
      ),
      onDismissed: (_) => onDelete(),
      child: ListTile(
        title: Text(
          _summary,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          [
            switch (draft.key) {
              DraftKey(isQuickTake: true) => l10n.quickTake,
              DraftKey(isPost: true) => l10n.draftOfPost,
              DraftKey(isMessage: true) => l10n.message,
              _ => l10n.draftOfComment,
            },
            l10n.timeAgo(draft.updatedAt),
          ].join('  ·  '),
        ),
        contentPadding: const EdgeInsets.only(left: AppSpacing.lg),
        trailing: IconButton(
          tooltip: l10n.delete,
          icon: const Icon(Icons.delete_outline_rounded),
          onPressed: onDelete,
        ),
        onTap: onTap,
      ),
    );
  }
}
