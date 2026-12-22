import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

class NotificationTile extends StatelessWidget {
  const NotificationTile(this.notification, {required this.onTap, super.key});

  final AppNotification notification;
  final VoidCallback onTap;

  static IconData _icon(String type) => switch (type) {
    'newReply' || 'newReplyToYou' || 'newDebateReply' => Icons.reply_rounded,
    'newMention' => Icons.alternate_email_rounded,
    'newMessage' ||
    'newDialogueMessages' ||
    'newDialogueBatchMessages' => Icons.chat_bubble_outline_rounded,
    'newMessageReaction' => Icons.add_reaction_outlined,
    'newEvent' ||
    'newEventInRadius' ||
    'editedEventInRadius' ||
    'newRSVP' ||
    'cancelledRSVP' => Icons.event_outlined,
    'newGroupPost' || 'newGroupOrganizer' => Icons.groups_outlined,
    'newTagPosts' => Icons.tag_rounded,
    'karmaPowersGained' => Icons.auto_awesome_outlined,
    'postSharedWithUser' ||
    'addedAsCoauthor' ||
    'coauthorRequestNotification' ||
    'coauthorAcceptNotification' => Icons.group_add_outlined,
    _ when type.contains('omment') => Icons.mode_comment_outlined,
    _ when type.contains('ost') => Icons.article_outlined,
    _ => Icons.notifications_none_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;
    final isRead = notification.isRead;
    final createdAt = notification.createdAt;
    return Semantics(
      label: isRead ? null : l10n.unread,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  _icon(notification.type),
                  size: 20,
                  color: isRead ? colors.onSurfaceVariant : colors.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  notification.message,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isRead ? colors.onSurfaceVariant : colors.onSurface,
                    fontWeight: isRead ? null : FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              if (createdAt != null)
                Text(
                  l10n.timeAgoShort(createdAt),
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
