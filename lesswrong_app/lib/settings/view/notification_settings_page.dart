import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/cubit/auth_cubit.dart';
import 'package:lesswrong_app/background/notification_poller.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/settings/cubit/settings_cubit.dart';
import 'package:lesswrong_app/settings/notification_settings.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Which news reaches the user, and how.
class NotificationSettingsPage extends StatelessWidget {
  const NotificationSettingsPage({super.key});

  Future<void> _toggleDevice(BuildContext context, {required bool on}) async {
    final settings = context.read<SettingsCubit>();
    if (on && !await NotificationPoller.requestPermission()) {
      if (context.mounted) {
        context.showMessage(
          context.l10n.notificationsDenied,
          action: SnackBarAction(
            label: context.l10n.settings,
            onPressed: NotificationPoller.openSettings,
          ),
        );
      }
      return;
    }
    settings.update(
      (settings) => settings.copyWith(backgroundNotifications: on),
    );
  }

  Future<void> _update(BuildContext context, Json changes) async {
    try {
      await context.read<AuthCubit>().updateSettings(changes);
    } on ApiException catch (error) {
      if (context.mounted) context.showFailure(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final user = context.watch<AuthCubit>().state.user;
    final isOnDevice = context.select<SettingsCubit, bool>(
      (settings) => settings.state.backgroundNotifications,
    );
    final kinds = {
      'notificationRepliesToMyComments': l10n.notifyReplies,
      'notificationCommentsOnSubscribedPost': l10n.notifyPostComments,
      'notificationNewMention': l10n.notifyMentions,
      'notificationPrivateMessage': l10n.notifyMessages,
      'notificationSubscribedUserPost': l10n.notifyUserPosts,
      'notificationSubscribedUserComment': l10n.notifyUserComments,
      'notificationShortformContent': l10n.notifyQuickTakes,
      'notificationSubscribedTagPost': l10n.notifyTopicPosts,
      'notificationSubscribedSequencePost': l10n.notifySequencePosts,
      'notificationEventInRadius': l10n.notifyEvents,
    };
    final flags = {
      'auto_subscribe_to_my_posts': l10n.followOwnPosts,
      'auto_subscribe_to_my_comments': l10n.followOwnComments,
      'emailSubscribedToCurated': l10n.emailCurated,
    };
    return Scaffold(
      appBar: AppBar(title: Text(l10n.inboxNotifications)),
      body: ReadableWidth(
        child: ListView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.xxl,
          ),
          children: [
            if (NotificationPoller.isSupported)
              SwitchListTile(
                title: Text(l10n.notifyDevice),
                subtitle: Text(l10n.notifyDeviceHint),
                value: isOnDevice,
                onChanged: (value) => _toggleDevice(context, on: value),
              ),
            if (user != null) ...[
              SectionHeader(l10n.notifyAbout),
              const _ChannelLabels(),
              for (final MapEntry(key: name, value: label) in kinds.entries)
                _KindTile(
                  label: label,
                  channels: NotificationChannels.parse(user.setting(name)),
                  onChanged: (channels) =>
                      _update(context, {name: channels.toJson()}),
                ),
              const Divider(height: AppSpacing.xl),
              for (final MapEntry(key: name, value: label) in flags.entries)
                SwitchListTile(
                  title: Text(label),
                  value: user.setting(name) == true,
                  onChanged: (value) => _update(context, {name: value}),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Names the columns of buttons below. Each button says so itself to those
/// who cannot see them.
class _ChannelLabels extends StatelessWidget {
  const _ChannelLabels();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          for (final label in [
            context.l10n.notifyAppColumn,
            context.l10n.notifyEmailColumn,
          ])
            SizedBox(
              width: AppSpacing.minTouchTarget,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _KindTile extends StatelessWidget {
  const _KindTile({
    required this.label,
    required this.channels,
    required this.onChanged,
  });

  final String label;
  final NotificationChannels channels;
  final ValueChanged<NotificationChannels> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListTile(
      contentPadding: const EdgeInsets.only(
        left: AppSpacing.lg,
        right: AppSpacing.sm,
      ),
      title: Text(label),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: l10n.notifyInApp,
            color: channels.isOnSite
                ? null
                : Theme.of(context).colorScheme.outline,
            isSelected: channels.isOnSite,
            icon: const Icon(Icons.notifications_off_outlined),
            selectedIcon: const Icon(Icons.notifications_active_rounded),
            onPressed: () =>
                onChanged(channels.copyWith(isOnSite: !channels.isOnSite)),
          ),
          IconButton(
            tooltip: l10n.email,
            color: channels.isByEmail
                ? null
                : Theme.of(context).colorScheme.outline,
            isSelected: channels.isByEmail,
            icon: const Icon(Icons.mail_outline_rounded),
            selectedIcon: const Icon(Icons.mail_rounded),
            onPressed: () =>
                onChanged(channels.copyWith(isByEmail: !channels.isByEmail)),
          ),
        ],
      ),
    );
  }
}
