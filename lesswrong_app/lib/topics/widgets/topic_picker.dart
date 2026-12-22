import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/search/widgets/search_picker.dart';
import 'package:material_ui/material_ui.dart';

/// Picks a topic by name.
Future<TagBrief?> showTopicPicker(BuildContext context) async {
  final l10n = context.l10n;
  final hit = await showSearchPicker(
    context,
    index: SearchIndex.tags,
    hint: l10n.topicFind,
    leading: (_) => const Icon(Icons.tag_rounded),
    detail: (hit) => hit.snippet.map((span) => span.text).join(),
  );
  if (hit == null) return null;
  return TagBrief(
    id: hit.id,
    name: hit.title,
    slug: Uri.parse(hit.location).pathSegments.last,
  );
}
