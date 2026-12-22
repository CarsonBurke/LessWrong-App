import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

class ConversationTile extends StatelessWidget {
  const ConversationTile(
    this.conversation, {
    required this.userId,
    required this.onTap,
    super.key,
  });

  final Conversation conversation;
  final String userId;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final title = conversation.titleFor(userId);
    final activity = conversation.latestActivity;
    final weight = conversation.hasUnread ? FontWeight.w600 : null;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.xxs,
      ),
      leading: InitialAvatar(title),
      title: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleMedium?.copyWith(fontWeight: weight),
      ),
      subtitle: Text(
        conversation.preview,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: conversation.hasUnread
              ? colors.onSurface
              : colors.onSurfaceVariant,
        ),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (activity != null)
            Text(
              context.l10n.timeAgoShort(activity),
              style: theme.textTheme.bodySmall,
            ),
          if (conversation.hasUnread)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Badge(
                smallSize: 8,
                backgroundColor: colors.primary,
              ),
            ),
        ],
      ),
      onTap: onTap,
    );
  }
}
