import 'package:go_router/go_router.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/resource/resource.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Every topic on the site, the most written about first.
class TopicsPage extends StatelessWidget {
  const TopicsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final tags = getIt<TagsRepository>();
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.exploreTopics),
        actions: [
          IconButton(
            tooltip: l10n.searchTooltip,
            icon: const Icon(Icons.search_rounded),
            onPressed: () => context.push('/search?in=tags'),
          ),
        ],
      ),
      body: PagedProvider(
        create: () => PagedCubit(
          firstPage: (limit) => tags.watchAll(limit: limit),
          nextPage: (offset, limit) =>
              tags.fetchAll(offset: offset, limit: limit),
          idOf: (tag) => tag.id,
          pageSize: 100,
        ),
        child: PagedView<TagBrief>(
          hasDividers: false,
          itemBuilder: (_, tag) => TopicTile(tag),
        ),
      ),
    );
  }
}

/// A topic in a list.
class TopicTile extends StatelessWidget {
  const TopicTile(this.tag, {super.key});

  final TagBrief tag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      title: Text(tag.name, style: theme.textTheme.titleMedium),
      trailing: Text(
        context.l10n.postCount(tag.postCount),
        style: theme.textTheme.bodySmall,
      ),
      onTap: () => context.push(tag.location),
    );
  }
}
