import 'package:flutter/gestures.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' as intl;
import 'package:lesswrong_app/audio/audio.dart';
import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/navigation/link_preview_sheet.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/reader/widgets/event_card.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// The top of a post: what it is, who wrote it and when.
class ReaderHeader extends StatelessWidget {
  const ReaderHeader(
    this.post, {
    this.detail,
    this.document,
    this.sequenceId,
    super.key,
  });

  final Post post;

  /// `null` until the post itself has loaded.
  final PostDetail? detail;
  final ContentDocument? document;
  final String? sequenceId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final sequence = detail?.sequence;
    final linkUrl = post.linkUrl;
    final event = post.event;
    final label = switch (post) {
      Post(isDraft: true) => l10n.draft,
      Post(isQuestion: true) => l10n.question,
      Post(isEvent: true) => l10n.event,
      Post(isCurated: true) => l10n.postsTabCurated,
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.readingGutter,
        AppSpacing.lg,
        AppSpacing.readingGutter,
        AppSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (sequence != null)
            SelectionContainer.disabled(
              child: InkWell(
                onTap: () => context.push(sequence.location),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
                  child: Row(
                    children: [
                      Icon(
                        Icons.menu_book_rounded,
                        size: 16,
                        applyTextScaling: true,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          sequence.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else if (label != null)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
          Semantics(
            header: true,
            child: Text(post.title, style: theme.textTheme.headlineMedium),
          ),
          const SizedBox(height: AppSpacing.md),
          _Byline(post),
          if (detail case final detail? when detail.html.isNotEmpty)
            SelectionContainer.disabled(
              child: Padding(
                padding: const EdgeInsets.only(top: AppSpacing.md),
                child: ListenButton(
                  detail,
                  document: document,
                  sequenceId: sequenceId,
                ),
              ),
            ),
          if (event != null) ...[
            const SizedBox(height: AppSpacing.lg),
            SelectionContainer.disabled(child: EventCard(post, event)),
          ],
          if (linkUrl != null) ...[
            const SizedBox(height: AppSpacing.lg),
            SelectionContainer.disabled(child: _LinkCard(linkUrl)),
          ],
        ],
      ),
    );
  }
}

class _Byline extends StatefulWidget {
  const _Byline(this.post);

  final Post post;

  @override
  State<_Byline> createState() => _BylineState();
}

class _BylineState extends State<_Byline> {
  final List<TapGestureRecognizer> _recognizers = [];

  void _clear() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final post = widget.post;
    final authors = [?post.author, ...post.coauthors];
    final posted = post.postedAt?.toLocal();
    final minutes = post.readMinutes ?? 0;
    return Text.rich(
      TextSpan(
        children: [
          if (post.author == null) TextSpan(text: l10n.authorHidden),
          for (final (index, author) in authors.indexed) ...[
            if (index > 0) const TextSpan(text: ', '),
            TextSpan(
              text: author.displayName,
              style: TextStyle(color: theme.colorScheme.onSurface),
              recognizer: author.slug.isEmpty ? null : _open(author),
            ),
          ],
          if (posted != null)
            TextSpan(
              text:
                  '  ·  '
                  '${intl.DateFormat.yMMMd(l10n.localeName).format(posted)}',
            ),
          if (minutes > 0) TextSpan(text: '  ·  ${l10n.postMinutes(minutes)}'),
        ],
      ),
      style: theme.textTheme.bodySmall?.copyWith(fontSize: 14, height: 1.5),
    );
  }

  TapGestureRecognizer _open(UserBrief author) {
    final recognizer = TapGestureRecognizer()
      ..onTap = () => context.push(author.location);
    _recognizers.add(recognizer);
    return recognizer;
  }
}

/// Where a link post points.
class _LinkCard extends StatelessWidget {
  const _LinkCard(this.url);

  final String url;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final host = Uri.tryParse(url)?.host ?? '';
    return Card(
      child: ListTile(
        leading: Icon(
          Icons.link_rounded,
          color: theme.colorScheme.primary,
        ),
        title: Text(context.l10n.readerLinkPost),
        subtitle: Text(host.isEmpty ? url : host.replaceFirst('www.', '')),
        trailing: const Icon(Icons.arrow_outward_rounded, size: 18),
        onTap: () => openLink(context, url),
        onLongPress: () => showLinkPreview(context, url),
      ),
    );
  }
}
