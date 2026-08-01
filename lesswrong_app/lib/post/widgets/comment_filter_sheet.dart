import 'package:flutter/material.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';

/// Bottom sheet for choosing the minimum comment count a post must have.
///
/// Pops with the chosen value, or `null` if the sheet was dismissed.
class CommentFilterSheet extends StatefulWidget {
  const CommentFilterSheet({required this.initialValue, super.key});

  /// The thresholds offered by the slider.
  static const options = <int>[0, 5, 10, 25, 50, 100, 200];

  final int initialValue;

  /// Presents the sheet and resolves to the chosen threshold.
  static Future<int?> show(
    BuildContext context, {
    required int initialValue,
  }) {
    return showModalBottomSheet<int>(
      context: context,
      builder: (_) => CommentFilterSheet(initialValue: initialValue),
    );
  }

  @override
  State<CommentFilterSheet> createState() => _CommentFilterSheetState();
}

class _CommentFilterSheetState extends State<CommentFilterSheet> {
  late double _index;

  @override
  void initState() {
    super.initState();
    final selected = CommentFilterSheet.options.indexOf(widget.initialValue);
    _index = (selected < 0 ? 0 : selected).toDouble();
  }

  int get _value => CommentFilterSheet.options[_index.round()];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          0,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.filterTitle, style: theme.textTheme.titleLarge),
            const SizedBox(height: AppSpacing.lg),
            Text(
              _value == 0
                  ? l10n.filterAnyComments
                  : l10n.filterMinComments(_value),
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            Slider(
              value: _index,
              max: (CommentFilterSheet.options.length - 1).toDouble(),
              divisions: CommentFilterSheet.options.length - 1,
              label: _value == 0
                  ? l10n.filterAnyComments
                  : l10n.filterMinComments(_value),
              onChanged: (value) => setState(() => _index = value),
            ),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(_value),
              child: Text(l10n.filterApply),
            ),
          ],
        ),
      ),
    );
  }
}
