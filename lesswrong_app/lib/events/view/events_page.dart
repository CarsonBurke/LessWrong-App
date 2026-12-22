import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/feed/widgets/feed_sliver.dart';
import 'package:lesswrong_app/feed/widgets/post_tile.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Meetups to come, and the groups that hold them.
class EventsPage extends StatelessWidget {
  const EventsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.exploreEvents),
          bottom: TabBar(
            tabs: [
              Tab(text: l10n.eventsUpcoming),
              Tab(text: l10n.eventsGroups),
            ],
          ),
        ),
        body: const TabBarView(children: [_UpcomingTab(), _GroupsTab()]),
      ),
    );
  }
}

class _UpcomingTab extends StatefulWidget {
  const _UpcomingTab();

  @override
  State<_UpcomingTab> createState() => _UpcomingTabState();
}

class _UpcomingTabState extends State<_UpcomingTab>
    with AutomaticKeepAliveClientMixin {
  final _place = TextEditingController();

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = context.l10n;
    return PagedProvider(
      // Upcoming events number in the low hundreds, so all are fetched and
      // filtered here. No location permission needed.
      create: () => pagedFeed(const PostFeed.upcomingEvents(), pageSize: 200),
      child: Column(
        children: [
          _PlaceField(controller: _place, hint: l10n.eventsFilterHint),
          Expanded(
            child: ListenableBuilder(
              listenable: _place,
              builder: (context, _) => PagedView<Post>(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                emptyIcon: Icons.event_busy_outlined,
                where: (post) => _matches(_place.text, [
                  post.title,
                  post.event?.location ?? '',
                  if (post.event?.isOnline ?? false) l10n.online,
                ]),
                itemBuilder: (_, post) => PostTile(
                  post,
                  key: ValueKey(post.id),
                  showExcerpt: false,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GroupsTab extends StatefulWidget {
  const _GroupsTab();

  @override
  State<_GroupsTab> createState() => _GroupsTabState();
}

class _GroupsTabState extends State<_GroupsTab>
    with AutomaticKeepAliveClientMixin {
  final _place = TextEditingController();

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _place.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = context.l10n;
    return ResourceProvider<List<LocalGroup>>(
      watch: getIt<GroupsRepository>().watchAll,
      child: Column(
        children: [
          _PlaceField(controller: _place, hint: l10n.eventsFilterHint),
          Expanded(
            child: ListenableBuilder(
              listenable: _place,
              builder: (context, _) => ResourceView<List<LocalGroup>>(
                builder: (context, groups) {
                  final shown = [
                    for (final group in groups)
                      if (_matches(_place.text, [
                        group.name,
                        group.location,
                        if (group.isOnline) l10n.online,
                      ]))
                        group,
                  ];
                  if (shown.isEmpty) {
                    return [
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: AppEmptyView(
                          icon: Icons.groups_outlined,
                          title: l10n.searchEmptyTitle,
                        ),
                      ),
                    ];
                  }
                  return [
                    SliverReadableWidth(
                      sliver: SliverList.builder(
                        itemCount: shown.length,
                        itemBuilder: (_, index) => _GroupTile(shown[index]),
                      ),
                    ),
                  ];
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Whether every word of [query] starts a word in one of [fields].
bool _matches(String query, List<String> fields) {
  final text = ' ${fields.join(' ').toLowerCase()}';
  return query
      .toLowerCase()
      .split(RegExp(r'\s+'))
      .every((word) => word.isEmpty || text.contains(' $word'));
}

class _PlaceField extends StatelessWidget {
  const _PlaceField({required this.controller, required this.hint});

  final TextEditingController controller;
  final String hint;

  @override
  Widget build(BuildContext context) => ReadableWidth(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: TextField(
        controller: controller,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(Icons.place_outlined),
          isDense: true,
        ),
      ),
    ),
  );
}

class _GroupTile extends StatelessWidget {
  const _GroupTile(this.group);

  final LocalGroup group;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(
      group.isOnline ? Icons.public_rounded : Icons.groups_outlined,
    ),
    title: Text(group.name, style: Theme.of(context).textTheme.titleMedium),
    subtitle: Text(group.isOnline ? context.l10n.online : group.location),
    onTap: () => context.push('/groups/${group.id}'),
  );
}
