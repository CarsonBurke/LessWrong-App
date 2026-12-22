import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/comment/cubit/comment_thread_cubit.dart';
import 'package:lesswrong_app/comment/widgets/comment_tile.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_sliver_list/super_sliver_list.dart';

/// The visible comments of the nearest [CommentThreadCubit].
class ThreadSliver extends StatelessWidget {
  const ThreadSliver({
    required this.controller,
    required this.onReveal,
    this.listKey,
    this.postAuthorId,
    this.canReply = true,
    super.key,
  });

  final ListController controller;

  /// Asks the page to scroll to a comment, because it was just written or
  /// because what was on screen folded away.
  final ValueChanged<String> onReveal;

  /// Identifies the list's sliver, for reading its geometry.
  final Key? listKey;
  final String? postAuthorId;
  final bool canReply;

  @override
  Widget build(BuildContext context) =>
      BlocBuilder<CommentThreadCubit, CommentThreadState>(
        buildWhen: (previous, current) =>
            previous.entries != current.entries ||
            previous.focusedId != current.focusedId,
        builder: (context, thread) => SliverReadableWidth(
          sliver: SuperSliverList.builder(
            key: listKey,
            listController: controller,
            itemCount: thread.entries.length,
            itemBuilder: (context, index) => switch (thread.entries[index]) {
              final ThreadSection section => _SectionTitle(section),
              final ThreadComment entry => CommentTile(
                key: ValueKey(entry.comment.id),
                entry: entry,
                postAuthorId: postAuthorId,
                isFocused: entry.comment.id == thread.focusedId,
                canReply: canReply,
                onToggle: (id) => _toggle(context, id),
                onChanged: (comment) => _put(context, comment),
              ),
            },
          ),
        ),
      );

  void _toggle(BuildContext context, String commentId) {
    final cubit = context.read<CommentThreadCubit>()..toggle(commentId);
    // Folding from a guide line can take away what is on screen, so the
    // comment that was folded is brought back into view.
    final first = controller.isAttached ? controller.visibleRange?.$1 : null;
    if (first != null && cubit.state.indexOf(commentId) < first) {
      onReveal(commentId);
    }
  }

  void _put(BuildContext context, Comment comment) {
    final cubit = context.read<CommentThreadCubit>();
    final isNew = cubit.comments.every((known) => known.id != comment.id);
    cubit.put(comment);
    if (isNew) {
      cubit.reveal(comment.id);
      onReveal(comment.id);
    }
  }
}

/// Separates the answers to a question from the comments on it.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.section);

  final ThreadSection section;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      AppSpacing.lg,
      AppSpacing.xl,
      AppSpacing.lg,
      AppSpacing.sm,
    ),
    child: Semantics(
      header: true,
      child: Text(
        section.isAnswers
            ? context.l10n.answersCount(section.count)
            : context.l10n.commentsCount(section.count),
        style: Theme.of(context).textTheme.titleLarge,
      ),
    ),
  );
}
