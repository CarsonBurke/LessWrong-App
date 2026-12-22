import 'package:lesswrong_app/content/model/content_document.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// The post's table of contents, with the current section marked.
Future<void> showContentsSheet(
  BuildContext context, {
  required List<ContentHeading> headings,
  required int currentBlock,
  required ValueChanged<int> onSelected,
  required VoidCallback onComments,
}) {
  final current = headings.lastIndexWhere(
    (heading) => heading.block <= currentBlock,
  );
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (context) {
      final theme = Theme.of(context);
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: headings.length > 9 ? 0.75 : 0.55,
        maxChildSize: 0.92,
        builder: (context, controller) => ListView(
          controller: controller,
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.lg,
          ),
          children: [
            for (final (index, heading) in headings.indexed)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.only(
                  left: AppSpacing.xl + heading.level * AppSpacing.lg,
                  right: AppSpacing.lg,
                ),
                title: Text(
                  heading.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontSize: heading.level == 0 ? 18 : 16.5,
                    fontWeight: heading.level == 0
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: index == current ? theme.colorScheme.primary : null,
                  ),
                ),
                selected: index == current,
                onTap: () {
                  Navigator.pop(context);
                  onSelected(heading.block);
                },
              ),
            const Divider(height: AppSpacing.xl),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.xl,
              ),
              leading: const Icon(Icons.mode_comment_outlined, size: 20),
              title: Text(context.l10n.commentsTitle),
              onTap: () {
                Navigator.pop(context);
                onComments();
              },
            ),
          ],
        ),
      );
    },
  );
}
