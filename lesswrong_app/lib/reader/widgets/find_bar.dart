import 'package:equatable/equatable.dart';
import 'package:lesswrong_app/content/content_highlight.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

/// Where a phrase occurs in a post, and which occurrence is being looked at.
class FindResults extends Equatable {
  const FindResults({
    this.query = '',
    this.matches = const [],
    this.active = -1,
  });

  final String query;

  /// Each match is several highlights if it spans paragraphs.
  final List<List<ContentHighlight>> matches;

  /// Index into [matches], or -1.
  final int active;

  List<ContentHighlight> get highlights => [
    for (final (index, match) in matches.indexed)
      for (final part in match)
        if (index == active)
          ContentHighlight(
            flow: part.flow,
            start: part.start,
            end: part.end,
            kind: HighlightKind.activeSearch,
          )
        else
          part,
  ];

  FindResults withActive(int active) =>
      FindResults(query: query, matches: matches, active: active);

  /// Moves on by [step] matches, wrapping around at the ends.
  FindResults step(int step) =>
      matches.isEmpty ? this : withActive((active + step) % matches.length);

  @override
  List<Object?> get props => [query, matches, active];
}

/// Searches within the page.
class FindBar extends StatefulWidget {
  const FindBar({
    required this.results,
    required this.onChanged,
    required this.onStep,
    required this.onClose,
    super.key,
  });

  final FindResults results;
  final ValueChanged<String> onChanged;
  final ValueChanged<int> onStep;
  final VoidCallback onClose;

  @override
  State<FindBar> createState() => _FindBarState();
}

class _FindBarState extends State<FindBar> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final results = widget.results;
    final hasMatches = results.matches.isNotEmpty;
    return Row(
      children: [
        const SizedBox(width: AppSpacing.xs),
        IconButton(
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          icon: const Icon(Icons.close_rounded),
          onPressed: widget.onClose,
        ),
        Expanded(
          child: TextField(
            controller: _query,
            autofocus: true,
            textInputAction: TextInputAction.search,
            style: theme.textTheme.bodyLarge,
            decoration: InputDecoration(
              hintText: l10n.readerFind,
              filled: false,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
            onChanged: widget.onChanged,
            onSubmitted: (_) => widget.onStep(1),
          ),
        ),
        if (results.query.trim().length > 1)
          Text(
            '${results.active + 1}/${results.matches.length}',
            style: theme.textTheme.bodySmall,
          ),
        IconButton(
          tooltip: l10n.findPrevious,
          icon: const Icon(Icons.keyboard_arrow_up_rounded),
          onPressed: hasMatches ? () => widget.onStep(-1) : null,
        ),
        IconButton(
          tooltip: l10n.findNext,
          icon: const Icon(Icons.keyboard_arrow_down_rounded),
          onPressed: hasMatches ? () => widget.onStep(1) : null,
        ),
      ],
    );
  }
}
