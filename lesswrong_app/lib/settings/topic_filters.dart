import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/api/api.dart';
import 'package:lesswrong_app/auth/cubit/auth_cubit.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/repositories/repositories.dart';
import 'package:lesswrong_app/settings/cubit/settings_cubit.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// The reader's topic weights, which live with their account when they have
/// one and on the device otherwise.
extension TopicFilters on BuildContext {
  FilterSettings watchFilters() => _filters(
    select<AuthCubit, Json?>((auth) => auth.state.user?.filterSettings),
    select<SettingsCubit, FilterSettings>(
      (settings) => settings.state.filterSettings,
    ),
  );

  FilterSettings _filters(Json? account, FilterSettings device) =>
      account == null ? device : FilterSettings.fromJson(account);

  Future<void> updateFilters(
    FilterSettings Function(FilterSettings filters) change,
  ) async {
    final auth = read<AuthCubit>();
    final settings = read<SettingsCubit>();
    final user = auth.state.user;
    final updated = change(
      _filters(user?.filterSettings, settings.state.filterSettings),
    );
    if (user == null) {
      settings.update((settings) => settings.copyWith(filterSettings: updated));
      return;
    }
    try {
      await auth.updateSettings({'frontpageFilterSettings': updated.toJson()});
    } on ApiException catch (error) {
      if (mounted) showFailure(error);
    }
  }
}

String topicWeightLabel(AppLocalizations l10n, TopicWeight weight) =>
    switch (weight) {
      TopicWeight.hidden => l10n.weightHidden,
      TopicWeight.reduced => l10n.weightReduced,
      TopicWeight.normal => l10n.weightNormal,
      TopicWeight.boosted => l10n.weightBoosted,
      TopicWeight.required => l10n.weightRequired,
    };

/// Asks how much of a topic to show on the frontpage.
Future<void> showTopicWeightSheet(
  BuildContext context, {
  required String title,
  required TopicWeight selected,
  required ValueChanged<TopicWeight> onSelected,
  VoidCallback? onRemoved,
}) => showActionSheet(
  context,
  header: ListTile(
    title: Text(title, style: Theme.of(context).textTheme.titleLarge),
    subtitle: Text(context.l10n.weightExplanation),
  ),
  actions: [
    for (final weight in TopicWeight.values)
      SheetAction(
        icon: weight == selected
            ? Icons.radio_button_checked_rounded
            : Icons.radio_button_off_rounded,
        label: topicWeightLabel(context.l10n, weight),
        onSelected: () => onSelected(weight),
      ),
    if (onRemoved != null)
      SheetAction(
        icon: Icons.delete_outline_rounded,
        label: context.l10n.remove,
        isDestructive: true,
        onSelected: onRemoved,
      ),
  ],
);
