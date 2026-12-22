import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/settings/cubit/settings_cubit.dart';
import 'package:lesswrong_app/settings/topic_filters.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/topics/widgets/topic_picker.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// What the frontpage favours, and how lists of posts look.
class FeedSettingsPage extends StatefulWidget {
  const FeedSettingsPage({super.key});

  @override
  State<FeedSettingsPage> createState() => _FeedSettingsPageState();
}

class _FeedSettingsPageState extends State<FeedSettingsPage> {
  late final Stream<List<TagBrief>> _core = getIt<TagsRepository>()
      .watchCore()
      .map((snapshot) => snapshot.data);

  Future<void> _addTopic() async {
    final tag = await showTopicPicker(context);
    if (tag == null || !mounted) return;
    await context.updateFilters(
      (filters) => filters.withTopic(tag.id, tag.name, TopicWeight.boosted),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<SettingsCubit>();
    final settings = context.watch<SettingsCubit>().state;
    final filters = context.watchFilters();
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsFeed)),
      body: ReadableWidth(
        child: ListView(
          padding: EdgeInsets.only(
            bottom: MediaQuery.paddingOf(context).bottom + AppSpacing.xxl,
          ),
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: SegmentedButton(
                segments: [
                  ButtonSegment(
                    value: FeedDensity.comfortable,
                    icon: const Icon(Icons.view_agenda_outlined),
                    label: Text(l10n.densityComfortable),
                  ),
                  ButtonSegment(
                    value: FeedDensity.compact,
                    icon: const Icon(Icons.view_headline_rounded),
                    label: Text(l10n.densityCompact),
                  ),
                ],
                selected: {settings.density},
                onSelectionChanged: (selected) => cubit.update(
                  (settings) => settings.copyWith(density: selected.single),
                ),
              ),
            ),
            SwitchListTile(
              title: Text(l10n.settingsShowImages),
              value: settings.showImages,
              onChanged: (value) => cubit.update(
                (settings) => settings.copyWith(showImages: value),
              ),
            ),
            SwitchListTile(
              title: Text(l10n.settingsHideRead),
              value: settings.hideRead,
              onChanged: (value) => cubit.update(
                (settings) => settings.copyWith(hideRead: value),
              ),
            ),
            SectionHeader(l10n.settingsTopics),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Text(
                l10n.settingsTopicsHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _WeightTile(
              title: l10n.personalBlogposts,
              weight: filters.personalBlog,
              onSelected: (weight) => context.updateFilters(
                (filters) => filters.withPersonalBlog(weight),
              ),
            ),
            StreamBuilder(
              stream: _core,
              builder: (_, snapshot) => Column(
                children: [
                  for (final (id, name, isCore) in _topics(
                    snapshot.data ?? const [],
                    filters,
                  ))
                    _WeightTile(
                      key: ValueKey(id),
                      title: name,
                      weight: filters.weightOf(id),
                      onSelected: (weight) => context.updateFilters(
                        (filters) => filters.withTopic(id, name, weight),
                      ),
                      onRemoved: isCore
                          ? null
                          : () => context.updateFilters(
                              (filters) => filters.withoutTopic(id),
                            ),
                    ),
                ],
              ),
            ),
            ListTile(
              leading: const Icon(Icons.add_rounded),
              title: Text(l10n.topicAdd),
              onTap: _addTopic,
            ),
          ],
        ),
      ),
    );
  }

  /// The site's main topics are always on offer, followed by the reader's own.
  static List<(String, String, bool)> _topics(
    List<TagBrief> core,
    FilterSettings filters,
  ) {
    final coreIds = {for (final tag in core) tag.id};
    return [
      for (final tag in core) (tag.id, tag.name, true),
      for (final topic in filters.topics)
        if (!coreIds.contains(topic.tagId)) (topic.tagId, topic.tagName, false),
    ];
  }
}

class _WeightTile extends StatelessWidget {
  const _WeightTile({
    required this.title,
    required this.weight,
    required this.onSelected,
    this.onRemoved,
    super.key,
  });

  final String title;
  final TopicWeight weight;
  final ValueChanged<TopicWeight> onSelected;
  final VoidCallback? onRemoved;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      title: Text(title),
      trailing: Text(
        topicWeightLabel(context.l10n, weight),
        style: theme.textTheme.bodyMedium?.copyWith(
          color: weight == TopicWeight.normal
              ? theme.colorScheme.onSurfaceVariant
              : theme.colorScheme.primary,
        ),
      ),
      onTap: () => unawaited(
        showTopicWeightSheet(
          context,
          title: title,
          selected: weight,
          onSelected: onSelected,
          onRemoved: onRemoved,
        ),
      ),
    );
  }
}
