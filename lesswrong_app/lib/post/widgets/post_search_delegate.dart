import 'package:flutter/material.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/branded_progress_indicator.dart';

/// Search experience for the post feed.
///
/// Resolves to the submitted query, or `null` when the user backs out without
/// searching. Running the query is left to the caller so that this delegate
/// stays free of any bloc dependency.
///
/// To prefill the field, pass `query:` to `showSearch` — assigning [query] in
/// this constructor would not survive, because `showSearch` resets it.
class PostSearchDelegate extends SearchDelegate<String?> {
  PostSearchDelegate({required AppLocalizations l10n})
    : _l10n = l10n,
      super(searchFieldLabel: l10n.searchHint);

  final AppLocalizations _l10n;

  @override
  ThemeData appBarTheme(BuildContext context) {
    final theme = Theme.of(context);
    return theme.copyWith(
      inputDecorationTheme: InputDecorationTheme(
        border: InputBorder.none,
        hintStyle: theme.textTheme.bodyLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  @override
  TextStyle? get searchFieldStyle => null;

  @override
  List<Widget> buildActions(BuildContext context) {
    return [
      if (query.isNotEmpty)
        IconButton(
          icon: const Icon(Icons.clear),
          tooltip: _l10n.searchClear,
          onPressed: () => query = '',
        ),
    ];
  }

  @override
  Widget buildLeading(BuildContext context) {
    return IconButton(
      icon: const BackButtonIcon(),
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      onPressed: () => close(context, null),
    );
  }

  @override
  Widget buildResults(BuildContext context) {
    // `buildResults` runs during a build, so the route cannot be popped
    // synchronously. Hand the query back once this frame has settled.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) close(context, query);
    });
    return const Center(child: BrandedProgressIndicator());
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    final theme = Theme.of(context);

    if (query.trim().isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Text(
          _l10n.searchPrompt,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
      );
    }

    return ListView(
      children: [
        ListTile(
          leading: const Icon(Icons.search),
          title: Text(_l10n.searchFor(query)),
          onTap: () => close(context, query),
        ),
      ],
    );
  }
}
