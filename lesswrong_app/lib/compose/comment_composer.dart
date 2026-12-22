import 'dart:async';

import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/compose/markdown_sheet.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// What is being written.
sealed class ComposeTarget {
  const ComposeTarget({this.quote});

  /// Text to start with, as a quotation.
  final String? quote;

  /// Where an unfinished version is kept.
  DraftKey get draftKey;
}

final class ComposeComment extends ComposeTarget {
  const ComposeComment({
    this.postId,
    this.tagId,
    this.isAnswer = false,
    super.quote,
  });

  final String? postId;
  final String? tagId;
  final bool isAnswer;

  @override
  DraftKey get draftKey => tagId != null
      ? DraftKey.topic(tagId!)
      : DraftKey.reply(
          postId: postId,
          // An answer and a comment on the same question are separate thoughts.
          parentId: isAnswer ? 'answer' : null,
        );
}

final class ComposeReply extends ComposeTarget {
  const ComposeReply(this.parent, {super.quote});

  final Comment parent;

  @override
  DraftKey get draftKey =>
      DraftKey.reply(postId: parent.postId, parentId: parent.id);
}

/// A judgement of an older post, for the annual review of [year].
final class ComposeReview extends ComposeTarget {
  const ComposeReview(this.post, {required this.year});

  final Post post;
  final int year;

  @override
  DraftKey get draftKey => DraftKey.reply(postId: post.id, parentId: 'review');
}

final class ComposeQuickTake extends ComposeTarget {
  const ComposeQuickTake();

  @override
  DraftKey get draftKey => const DraftKey.quickTake();
}

final class ComposeEdit extends ComposeTarget {
  const ComposeEdit(this.comment);

  final Comment comment;

  @override
  DraftKey get draftKey => DraftKey.edit(comment.id);
}

/// Opens the comment editor and returns what was posted, or `null` if it was
/// closed. Unfinished text is kept for next time.
Future<Comment?> showCommentComposer(
  BuildContext context,
  ComposeTarget target,
) async {
  if (context.requireAccount() == null) return null;
  final l10n = context.l10n;
  final comments = getIt<CommentsRepository>();
  return showMarkdownSheet(
    context,
    switch (target) {
      ComposeComment(:final postId, :final tagId, :final isAnswer) =>
        MarkdownSheet(
          title: isAnswer ? l10n.composeAnswer : l10n.composeComment,
          action: l10n.post,
          draftKey: target.draftKey,
          quote: target.quote,
          send: (markdown) => comments.create(
            markdown: markdown,
            postId: postId,
            tagId: tagId,
            isAnswer: isAnswer,
          ),
        ),
      ComposeReply(:final parent) => MarkdownSheet(
        title: l10n.composeReplyTo(
          parent.author?.displayName ?? l10n.authorHidden,
        ),
        action: l10n.reply,
        draftKey: target.draftKey,
        quote: target.quote,
        header: _ParentQuote(parent),
        send: (markdown) => comments.create(
          markdown: markdown,
          postId: parent.postId,
          tagId: parent.tagId,
          parentId: parent.id,
        ),
      ),
      ComposeReview(:final post, :final year) => MarkdownSheet(
        title: l10n.reviewOf(post.title),
        action: l10n.post,
        draftKey: target.draftKey,
        header: const _ReviewPrompt(),
        send: (markdown) => comments.create(
          markdown: markdown,
          postId: post.id,
          reviewYear: year,
        ),
      ),
      ComposeQuickTake() => MarkdownSheet(
        title: l10n.composeQuickTake,
        action: l10n.post,
        draftKey: target.draftKey,
        send: (markdown) =>
            comments.create(markdown: markdown, isQuickTake: true),
      ),
      ComposeEdit(:final comment) => MarkdownSheet(
        title: l10n.edit,
        action: l10n.save,
        draftKey: target.draftKey,
        load: () => comments.fetchForEditing(comment.id),
        sitePage: ApiConfig.webUrl(comment.location),
        send: (markdown) => comments.edit(comment.id, markdown),
      ),
    },
  );
}

/// Questions a good review answers.
class _ReviewPrompt extends StatelessWidget {
  const _ReviewPrompt();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Text(
      context.l10n.reviewPrompt,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );
}

/// What is being replied to, for reference while writing.
class _ParentQuote extends StatefulWidget {
  const _ParentQuote(this.parent);

  final Comment parent;

  @override
  State<_ParentQuote> createState() => _ParentQuoteState();
}

class _ParentQuoteState extends State<_ParentQuote> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    final content = ContentView(
      widget.parent.html,
      theme: ContentTheme.of(context).small.muted(),
    );
    return GestureDetector(
      onTap: () => setState(() => _isExpanded = !_isExpanded),
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.md),
        padding: const EdgeInsets.only(left: AppSpacing.md),
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
              width: 2,
            ),
          ),
        ),
        child: _isExpanded
            ? SelectionArea(child: content)
            : IgnorePointer(
                child: ClippedContent(maxHeight: 72, child: content),
              ),
      ),
    );
  }
}
