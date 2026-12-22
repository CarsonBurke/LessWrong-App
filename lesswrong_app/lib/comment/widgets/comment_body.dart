import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/content/content_highlight.dart';
import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/content/widgets/selection_actions.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/votes_repository.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/voting.dart';
import 'package:lesswrong_app/widgets/back_clears_selection.dart';
import 'package:material_ui/material_ui.dart';

/// A comment's text, with the passages people reacted to underlined.
class CommentBody extends StatelessWidget {
  const CommentBody(
    this.comment, {
    this.onQuote,
    this.isSelectable = true,
    super.key,
  });

  final Comment comment;

  /// Starts a reply quoting the selected text.
  final ValueChanged<String>? onQuote;
  final bool isSelectable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (comment.isDeleted) {
      return Text(
        comment.deletedReason.isEmpty
            ? context.l10n.commentDeleted
            : context.l10n.commentDeletedBecause(comment.deletedReason),
        style: theme.textTheme.bodySmall?.copyWith(
          fontStyle: FontStyle.italic,
        ),
      );
    }
    final votes = context.select<InteractionsCubit, Votes>(
      (cubit) => cubit.state.votesOf(comment.id, comment.votes),
    );
    final quotes = votes.inlineReactions;
    final contentTheme = ContentTheme.of(context).compact;
    Widget body = ContentView(
      comment.html,
      theme: comment.isRetracted
          ? contentTheme.copyWith(
              body: contentTheme.muted().body.copyWith(
                decoration: TextDecoration.lineThrough,
              ),
            )
          : contentTheme,
      findHighlights: quotes.isEmpty
          ? null
          : (document) => findQuotes(document, quotes.keys),
      onHighlightTap: (highlight) => showReactionDetails(
        context,
        kind: DocumentKind.comment,
        id: comment.id,
        votes: comment.votes,
        quote: highlight.data,
      ),
    );
    if (isSelectable) {
      body = SelectionActions(
        onQuote: onQuote,
        onReact: votes.hasReactions
            ? (text) => showReactionPicker(
                context,
                kind: DocumentKind.comment,
                id: comment.id,
                votes: comment.votes,
                quote: text,
              )
            : null,
        child: BackClearsSelection(child: body),
      );
    }
    if (!comment.isRetracted) return body;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          context.l10n.commentRetracted,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.error,
          ),
        ),
        body,
      ],
    );
  }
}

/// Highlights for passages that reactions are attached to.
List<ContentHighlight> findQuotes(
  ContentDocument document,
  Iterable<String> quotes,
) {
  final searcher = ContentSearcher(document);
  return [
    for (final quote in quotes)
      ...searcher.findQuote(quote, HighlightKind.reaction),
  ];
}
