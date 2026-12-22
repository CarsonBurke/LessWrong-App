import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/topics/widgets/topic_picker.dart';
import 'package:material_ui/material_ui.dart';

/// The last choices before [draft] is public. Returns it with those made, or
/// `null` if the writer thought better of it.
Future<PostDraft?> showPublishSheet(BuildContext context, PostDraft draft) =>
    showModalBottomSheet<PostDraft>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (_) => _PublishSheet(draft),
    );

class _PublishSheet extends StatefulWidget {
  const _PublishSheet(this.draft);

  final PostDraft draft;

  @override
  State<_PublishSheet> createState() => _PublishSheetState();
}

class _PublishSheetState extends State<_PublishSheet> {
  late PostDraft _draft = widget.draft;
  late final Stream<List<TagBrief>> _core = getIt<TagsRepository>()
      .watchCore()
      .map((snapshot) => snapshot.data);

  void _toggle(TagBrief tag, {required bool isSelected}) => setState(
    () => _draft = _draft.copyWith(
      tags: [
        for (final other in _draft.tags)
          if (other.id != tag.id) other,
        if (isSelected) tag,
      ],
    ),
  );

  Future<void> _addTopic() async {
    final tag = await showTopicPicker(context);
    if (tag != null && mounted) _toggle(tag, isSelected: true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final chosen = {for (final tag in _draft.tags) tag.id};
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.draft.title, style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.lg),
            if (widget.draft.isOwn) ...[
              Text(l10n.exploreTopics, style: theme.textTheme.titleSmall),
              const SizedBox(height: AppSpacing.sm),
              StreamBuilder(
                stream: _core,
                builder: (context, snapshot) => Wrap(
                  spacing: AppSpacing.sm,
                  children: [
                    for (final tag in [
                      ..._draft.tags,
                      for (final tag in snapshot.data ?? const <TagBrief>[])
                        if (!chosen.contains(tag.id)) tag,
                    ])
                      FilterChip(
                        label: Text(tag.name),
                        selected: chosen.contains(tag.id),
                        onSelected: (isSelected) =>
                            _toggle(tag, isSelected: isSelected),
                      ),
                    ActionChip(
                      avatar: const Icon(Icons.add_rounded, size: 18),
                      label: Text(l10n.topicAdd),
                      onPressed: _addTopic,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.publishFrontpage),
              subtitle: Text(l10n.publishFrontpageHint),
              value: _draft.submitToFrontpage,
              onChanged: (value) => setState(
                () => _draft = _draft.copyWith(submitToFrontpage: value),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: () => Navigator.pop(context, _draft),
              child: Text(widget.draft.isDraft ? l10n.publish : l10n.save),
            ),
          ],
        ),
      ),
    );
  }
}
