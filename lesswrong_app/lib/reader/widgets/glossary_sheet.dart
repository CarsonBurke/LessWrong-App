import 'package:lesswrong_app/content/content_highlight.dart';
import 'package:lesswrong_app/content/widgets/content_view.dart';
import 'package:lesswrong_app/models/models.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Marks the first place each glossary term is used.
List<ContentHighlight> findGlossaryTerms(
  ContentSearcher searcher,
  List<GlossaryTerm> glossary,
) => [
  for (final entry in glossary)
    for (final name in {entry.term, ...entry.alternatives})
      ...?searcher
          .findAll(name, HighlightKind.term, wholeWords: true, limit: 1)
          .firstOrNull,
];

/// Explains [name], which is a term or one of its alternatives.
Future<void> showGlossaryTerm(
  BuildContext context,
  List<GlossaryTerm> glossary,
  String? name,
) async {
  final entry = glossary
      .where((entry) => entry.term == name || entry.alternatives.contains(name))
      .firstOrNull;
  if (entry == null) return;
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.readingGutter,
            0,
            AppSpacing.readingGutter,
            AppSpacing.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                entry.term,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: AppSpacing.sm),
              SelectionArea(child: ContentView(entry.definitionHtml)),
            ],
          ),
        ),
      ),
    ),
  );
}
