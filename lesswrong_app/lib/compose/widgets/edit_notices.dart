import 'package:flutter/services.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Says that changes from an earlier visit were brought back, and offers to
/// throw them away. If there [hasConflict], somebody has to choose.
class RestoredBanner extends StatelessWidget {
  const RestoredBanner({
    required this.hasConflict,
    required this.onDiscard,
    required this.onKeep,
    super.key,
  });

  final bool hasConflict;
  final VoidCallback onDiscard;
  final VoidCallback onKeep;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MaterialBanner(
      content: Text(hasConflict ? l10n.draftConflict : l10n.draftRestored),
      actions: [
        TextButton(
          onPressed: onDiscard,
          child: Text(
            hasConflict ? l10n.draftUseSite : l10n.draftDiscardChanges,
          ),
        ),
        TextButton(
          onPressed: onKeep,
          child: Text(hasConflict ? l10n.draftUseMine : l10n.draftKeepChanges),
        ),
      ],
    );
  }
}

/// Stands in for the editor of something that only the site can edit without
/// damaging it.
class SiteOnlyView extends StatelessWidget {
  const SiteOnlyView({required this.page, this.unsentText, super.key});

  /// Where the site edits it.
  final Uri page;

  /// Changes made here before it was turned into something only the site can
  /// edit.
  final String? unsentText;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppEmptyView(
      icon: Icons.edit_note_rounded,
      title: l10n.richTextTitle,
      message: l10n.richTextMessage,
      action: Column(
        children: [
          FilledButton(
            onPressed: () async {
              await openSitePage(context, page);
              // What it says here is out of date now.
              if (context.mounted) await Navigator.maybePop(context);
            },
            child: Text(l10n.richTextEditOnSite),
          ),
          if (unsentText case final text?)
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: text));
                if (context.mounted) context.showMessage(l10n.textCopied);
              },
              child: Text(l10n.richTextCopyUnsent),
            ),
        ],
      ),
    );
  }
}

/// Says that saving from here changes how something is stored.
class RichTextNotice extends StatelessWidget {
  const RichTextNotice({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.lg,
      vertical: AppSpacing.xs,
    ),
    child: Text(
      context.l10n.richTextNotice,
      style: Theme.of(context).textTheme.bodySmall,
    ),
  );
}
