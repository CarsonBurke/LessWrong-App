import 'package:flutter/material.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';

/// Strip of dismissible chips summarising the filters currently narrowing
/// the feed.
class ActiveFiltersBar extends StatelessWidget {
  const ActiveFiltersBar({
    required this.searchQuery,
    required this.minComments,
    required this.onClearSearch,
    required this.onClearMinComments,
    super.key,
  });

  final String searchQuery;
  final int minComments;
  final VoidCallback onClearSearch;
  final VoidCallback onClearMinComments;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return Material(
      color: theme.colorScheme.surfaceContainerHigh,
      child: SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          children: [
            if (searchQuery.isNotEmpty)
              _FilterChip(
                label: l10n.searchChipLabel(searchQuery),
                tooltip: l10n.searchClear,
                onDeleted: onClearSearch,
              ),
            if (minComments > 0)
              _FilterChip(
                label: l10n.filterMinComments(minComments),
                tooltip: l10n.filterClear,
                onDeleted: onClearMinComments,
              ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.tooltip,
    required this.onDeleted,
  });

  final String label;
  final String tooltip;
  final VoidCallback onDeleted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: AppSpacing.sm),
      child: Center(
        child: Chip(
          label: Text(label),
          deleteIcon: const Icon(Icons.close, size: 16),
          deleteButtonTooltipMessage: tooltip,
          onDeleted: onDeleted,
        ),
      ),
    );
  }
}
