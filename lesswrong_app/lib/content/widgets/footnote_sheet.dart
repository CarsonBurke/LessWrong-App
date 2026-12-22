import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/content/widgets/content_block_view.dart';
import 'package:lesswrong_app/content/widgets/content_scope.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Shows a footnote where the reader is, instead of sending them to the end of
/// the page and back.
void showFootnote(BuildContext context, ContentScope scope, FootnoteRun run) {
  final footnote = scope.document.footnotes[run.id];
  if (footnote == null) {
    // The note is somewhere in the text.
    final block = [
      for (final prefix in const ['fn', 'fn-', 'fn:', ''])
        ?scope.document.blockAt('$prefix${run.id}'),
    ].firstOrNull;
    if (block != null) scope.onAnchorTap?.call(block);
    return;
  }
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    builder: (context) => _FootnoteSheet(scope: scope, footnote: footnote),
  );
}

class _FootnoteSheet extends StatelessWidget {
  const _FootnoteSheet({required this.scope, required this.footnote});

  final ContentScope scope;
  final Footnote footnote;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.7,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.readingGutter,
          0,
          AppSpacing.readingGutter,
          AppSpacing.xl,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                context.l10n.footnoteTitle(footnote.label),
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              SelectionArea(
                child: ContentScope(
                  document: scope.document,
                  theme: scope.theme,
                  onLinkTap: (href) {
                    Navigator.pop(context);
                    scope.onLinkTap?.call(href);
                  },
                  onLinkLongPress: scope.onLinkLongPress,
                  child: ContentBlocks(footnote.children),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
