import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/feed/widgets/feed_sliver.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/subscriptions/widgets/follow_button.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// One group: what it is, how to reach it and what it is up to.
class GroupPage extends StatelessWidget {
  const GroupPage(this.groupId, {super.key});

  final String groupId;

  @override
  Widget build(BuildContext context) => ResourceProvider<LocalGroup>(
    watch: () => getIt<GroupsRepository>().watchGroup(groupId),
    child: Builder(
      builder: (context) {
        final group = context.watch<ResourceCubit<LocalGroup>>().state.data;
        return Scaffold(
          body: ResourceView<LocalGroup>(
            header: [
              SliverAppBar(
                pinned: true,
                title: ScrolledTitle(group?.name ?? ''),
              ),
            ],
            builder: (context, group) => [
              SliverReadableWidth(
                sliver: SliverToBoxAdapter(child: _GroupIntroduction(group)),
              ),
              SliverReadableWidth(
                sliver: SliverToBoxAdapter(
                  child: SectionHeader(context.l10n.eventsUpcoming),
                ),
              ),
              FeedSliver<LocalGroup>(
                PostFeed.inGroup(group.id, eventsOnly: true),
                emptyTitle: context.l10n.eventsNone,
                isInline: true,
              ),
              SliverReadableWidth(
                sliver: SliverToBoxAdapter(
                  child: SectionHeader(context.l10n.posts),
                ),
              ),
              FeedSliver<LocalGroup>(PostFeed.inGroup(group.id)),
            ],
          ),
        );
      },
    ),
  );
}

class _GroupIntroduction extends StatelessWidget {
  const _GroupIntroduction(this.group);

  final LocalGroup group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
            child: Text(group.name, style: theme.textTheme.headlineMedium),
          ),
          if (group.isInactive)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                0,
              ),
              child: Text(
                l10n.groupInactive,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.error,
                ),
              ),
            ),
          ListTile(
            leading: Icon(
              group.isOnline ? Icons.public_rounded : Icons.place_outlined,
            ),
            title: Text(group.isOnline ? l10n.online : group.location),
            trailing: FollowButton(SubscriptionKind.groupEvents.to(group.id)),
          ),
          if (group.organizers.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.people_outline_rounded),
              title: Wrap(
                spacing: AppSpacing.sm,
                children: [
                  for (final organizer in group.organizers)
                    ActionChip(
                      label: Text(organizer.displayName),
                      onPressed: () => context.push(organizer.location),
                    ),
                ],
              ),
            ),
          if (group.contactInfo.isNotEmpty)
            ListTile(
              leading: const Icon(Icons.alternate_email_rounded),
              title: SelectableText(group.contactInfo),
            ),
          for (final MapEntry(key: label, value: url) in group.links.entries)
            ListTile(
              leading: const Icon(Icons.link_rounded),
              title: Text(label),
              onTap: () => openLink(
                context,
                url.contains('://') ? url : 'https://$url',
              ),
            ),
          if (group.html.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.sm,
                AppSpacing.lg,
                0,
              ),
              child: ExpandableContent(group.html),
            ),
        ],
      ),
    );
  }
}
