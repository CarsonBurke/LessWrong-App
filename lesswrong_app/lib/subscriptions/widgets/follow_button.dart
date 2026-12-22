import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/subscriptions/widgets/subscriptions_loader.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:material_ui/material_ui.dart';

/// Follows somebody or something, or stops.
class FollowButton extends StatelessWidget {
  const FollowButton(this.subscription, {super.key});

  final Subscription subscription;

  @override
  Widget build(BuildContext context) {
    // Nobody follows themselves.
    if (subscription.documentId == context.watchAccountId()) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    return SubscriptionsLoader(
      subscriptions: [subscription],
      builder: (context, isOn, {required isLoading}) {
        final isFollowing = isOn(subscription) ?? false;
        void toggle() {
          if (context.requireAccount() == null) return;
          context
              .read<InteractionsCubit>()
              .setSubscribed(subscription, isSubscribed: !isFollowing)
              .ignore();
        }

        final onPressed = isLoading ? null : toggle;
        return isFollowing
            ? OutlinedButton(onPressed: onPressed, child: Text(l10n.following))
            : FilledButton.tonal(
                onPressed: onPressed,
                child: Text(l10n.follow),
              );
      },
    );
  }
}
