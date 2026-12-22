import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/auth/require_account.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/subscriptions/widgets/subscriptions_sheet.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/interactions_cubit.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

typedef _All = Map<String, List<Followed>>;

/// Who and what the user follows, to change or be rid of.
class SubscriptionsPage extends StatelessWidget {
  const SubscriptionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final userId = context.watchAccountId();
    return ResourceProvider<_All>(
      watch: () => getIt<SubscriptionsRepository>().watchAll(userId!),
      child: Scaffold(
        body: ResourceView<_All>(
          header: [
            SliverAppBar(pinned: true, title: Text(l10n.following)),
          ],
          builder: (_, followed) => followed.isEmpty
              ? [
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: AppEmptyView(
                      icon: Icons.notifications_none_rounded,
                      title: l10n.subscriptionsEmpty,
                      message: l10n.subscriptionsEmptyMessage,
                    ),
                  ),
                ]
              : [
                  for (final (collection, title) in [
                    ('Users', l10n.people),
                    ('Tags', l10n.exploreTopics),
                    ('Posts', l10n.posts),
                    ('Sequences', l10n.exploreSequences),
                    ('Localgroups', l10n.eventsGroups),
                    ('Comments', l10n.commentsTitle),
                  ])
                    if (followed[collection] case final all?) ...[
                      SliverReadableWidth(
                        sliver: SliverToBoxAdapter(child: SectionHeader(title)),
                      ),
                      SliverReadableWidth(
                        sliver: SliverList.builder(
                          itemCount: all.length,
                          itemBuilder: (_, index) =>
                              _Tile(collection, all[index]),
                        ),
                      ),
                    ],
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height:
                          MediaQuery.paddingOf(context).bottom + AppSpacing.xxl,
                    ),
                  ),
                ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.collection, this.followed);

  final String collection;
  final Followed followed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final interactions = context.watch<InteractionsCubit>().state;
    final kinds = [
      for (final kind in SubscriptionKind.values)
        if (kind.collection == collection) kind,
    ];
    final active = [
      for (final kind in kinds)
        if (interactions.subscriptionOf(
              kind.to(followed.id),
              original: followed.kinds.contains(kind),
            ) ??
            false)
          kind,
    ];
    final title = followed.title.isEmpty
        ? l10n.subscriptionGone
        : followed.title;
    return ListTile(
      title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        active.isEmpty
            ? l10n.subscriptionOff
            : active.map((kind) => subscriptionLabel(l10n, kind)).join(' · '),
      ),
      trailing: IconButton(
        tooltip: l10n.subscriptionChange,
        icon: Icon(
          active.isEmpty
              ? Icons.notifications_off_outlined
              : Icons.notifications_active_outlined,
        ),
        // Where there is only one thing to follow, that is the choice.
        onPressed: () => kinds.length == 1
            ? unawaited(
                context.read<InteractionsCubit>().setSubscribed(
                  kinds.single.to(followed.id),
                  isSubscribed: active.isEmpty,
                ),
              )
            : showSubscriptionsSheet(context, {
                title: [
                  for (final kind in kinds)
                    SubscriptionOption(
                      kind.to(followed.id),
                      subscriptionLabel(l10n, kind),
                    ),
                ],
              }),
      ),
      onTap: followed.location.isEmpty
          ? null
          : () => context.push(followed.location),
    );
  }
}
