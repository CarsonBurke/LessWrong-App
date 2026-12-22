import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/subscriptions/widgets/subscriptions_loader.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Something to be told about.
class SubscriptionOption {
  const SubscriptionOption(
    this.subscription,
    this.label, {
    this.isOnByDefault = false,
  });

  final Subscription subscription;
  final String label;

  /// What holds as long as the user has not decided.
  final bool isOnByDefault;
}

/// Everything there is to know about what a person does.
List<SubscriptionOption> userSubscriptions(
  AppLocalizations l10n,
  UserBrief user,
) => [
  for (final kind in const [
    SubscriptionKind.userActivity,
    SubscriptionKind.userPosts,
    SubscriptionKind.userQuickTakes,
    SubscriptionKind.userComments,
  ])
    SubscriptionOption(kind.to(user.id), subscriptionLabel(l10n, kind)),
];

/// What [kind] brings, next to the name of what it is about.
String subscriptionLabel(AppLocalizations l10n, SubscriptionKind kind) =>
    switch (kind) {
      SubscriptionKind.userActivity => l10n.followInFeed,
      SubscriptionKind.userQuickTakes => l10n.followQuickTakes,
      SubscriptionKind.userPosts ||
      SubscriptionKind.tagPosts ||
      SubscriptionKind.sequencePosts => l10n.followPosts,
      SubscriptionKind.userComments ||
      SubscriptionKind.postComments => l10n.followComments,
      SubscriptionKind.commentReplies => l10n.followReplies,
      SubscriptionKind.groupEvents => l10n.followEvents,
    };

/// Chooses what to be told about. The sections have a title each, which is
/// empty where the options speak for themselves.
Future<void> showSubscriptionsSheet(
  BuildContext context,
  Map<String, List<SubscriptionOption>> sections,
) async {
  if (context.requireAccount() == null) return;
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _SubscriptionsSheet(sections),
  );
}

class _SubscriptionsSheet extends StatefulWidget {
  const _SubscriptionsSheet(this.sections);

  final Map<String, List<SubscriptionOption>> sections;

  @override
  State<_SubscriptionsSheet> createState() => _SubscriptionsSheetState();
}

class _SubscriptionsSheetState extends State<_SubscriptionsSheet> {
  late final List<Subscription> _subscriptions = [
    for (final options in widget.sections.values)
      for (final option in options) option.subscription,
  ];

  @override
  Widget build(BuildContext context) => SubscriptionsLoader(
    subscriptions: _subscriptions,
    builder: (context, isOn, {required isLoading}) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (index, MapEntry(key: title, value: options))
                in widget.sections.entries.indexed) ...[
              if (title.isNotEmpty) SectionHeader(title, isAtTop: index == 0),
              for (final option in options)
                SwitchListTile(
                  title: Text(option.label),
                  value: isOn(option.subscription) ?? option.isOnByDefault,
                  onChanged: isLoading
                      ? null
                      : (value) => context
                            .read<InteractionsCubit>()
                            .setSubscribed(
                              option.subscription,
                              isSubscribed: value,
                            )
                            .ignore(),
                ),
            ],
          ],
        ),
      ),
    ),
  );
}
