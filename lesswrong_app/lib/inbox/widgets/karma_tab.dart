import 'package:intl/intl.dart' as intl;
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/navigation/open_link.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/voting/reaction_types.dart';
import 'package:lesswrong_app/voting/widgets/reaction_icon.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// How the community has voted on the user's writing lately.
class KarmaTab extends StatefulWidget {
  const KarmaTab({super.key});

  @override
  State<KarmaTab> createState() => _KarmaTabState();
}

class _KarmaTabState extends State<KarmaTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  Stream<Snapshot<KarmaReport>> _load() async* {
    final inbox = getIt<InboxRepository>();
    final report = await inbox.fetchKarmaReport();
    yield Snapshot(report);
    // Seen now, so the site can start its next batch.
    if (report.latest.isNotEmpty) {
      try {
        await inbox.acknowledgeKarma(report);
      } on ApiException {
        // It will come up again next time.
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = context.l10n;
    return ResourceProvider<KarmaReport>(
      watch: _load,
      child: ResourceView<KarmaReport>(
        builder: (context, report) {
          final sections = [
            (l10n.karmaNew, report.latest),
            (l10n.periodDay, report.today),
            (l10n.periodWeek, report.thisWeek),
          ];
          final nextUpdate = switch (report.nextUpdate?.toLocal()) {
            final date? => l10n.karmaNextUpdate(
              intl.DateFormat.MMMEd(l10n.localeName).add_jm().format(date),
            ),
            null => null,
          };
          if (sections.every((section) => section.$2.isEmpty)) {
            return [
              SliverFillRemaining(
                hasScrollBody: false,
                child: AppEmptyView(
                  icon: Icons.star_border_rounded,
                  title: l10n.karmaEmpty,
                  message: nextUpdate,
                ),
              ),
            ];
          }
          return [
            for (final (title, changes) in sections)
              if (changes.isNotEmpty)
                SliverReadableWidth(
                  sliver: SliverList.list(
                    children: [
                      SectionHeader('$title  ${_signed(_sum(changes))}'),
                      for (final change in changes) _KarmaTile(change),
                    ],
                  ),
                ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Text(
                  nextUpdate ?? '',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          ];
        },
      ),
    );
  }

  static int _sum(List<KarmaChange> changes) =>
      changes.fold(0, (sum, change) => sum + change.change);
}

String _signed(int change) => change > 0 ? '+$change' : '$change';

class _KarmaTile extends StatelessWidget {
  const _KarmaTile(this.change);

  final KarmaChange change;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final about = change.about;
    final location = change.location;
    final isLoss = change.change < 0;
    final color = isLoss ? theme.colorScheme.error : theme.colorScheme.primary;
    return ListTile(
      leading: SizedBox(
        width: 48,
        child: Semantics(
          label: _signed(change.change),
          excludeSemantics: true,
          child: Row(
            children: [
              Icon(
                isLoss
                    ? Icons.arrow_downward_rounded
                    : Icons.arrow_upward_rounded,
                size: 16,
                color: color,
              ),
              const SizedBox(width: AppSpacing.xxs),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${change.change.abs()}',
                    style: theme.textTheme.titleMedium?.copyWith(color: color),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      title: Text(
        change.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium,
      ),
      subtitle: change.reactions.isEmpty && about == null
          ? null
          : Wrap(
              spacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (about != null)
                  Text(
                    context.l10n.karmaOn(about),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                for (final reaction in change.reactions.toSet())
                  ReactionIcon(ReactionType.of(reaction), size: 16),
              ],
            ),
      onTap: location == null ? null : () => openLocation(context, location),
    );
  }
}
