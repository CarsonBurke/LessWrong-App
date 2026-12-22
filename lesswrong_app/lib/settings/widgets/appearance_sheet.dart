import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/settings/cubit/settings_cubit.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// Adjusts how pages look, while the page stays in view above.
Future<void> showAppearanceSheet(BuildContext context) => showModalBottomSheet(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  // The point is to see the effect.
  barrierColor: Colors.transparent,
  elevation: 12,
  builder: (_) => const SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.only(bottom: AppSpacing.lg),
      child: AppearanceControls(),
    ),
  ),
);

class AppearanceControls extends StatelessWidget {
  const AppearanceControls({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<SettingsCubit>();
    final settings = context.watch<SettingsCubit>().state;
    final reading = settings.reading;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (final theme in ReadingTheme.values)
                Expanded(
                  child: _ThemeSwatch(
                    theme: theme,
                    isSelected: theme == settings.theme,
                    onTap: () => cubit.update(
                      (settings) => settings.copyWith(theme: theme),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          ChoiceBar(
            padding: EdgeInsets.zero,
            options: ReadingFont.values,
            selected: reading.font,
            label: (font) => Text(
              font.label,
              style: TextStyle(
                fontFamily: font.family,
                fontSize: 15 * font.scale,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            onSelected: (font) => cubit.updateReading(
              (reading) => reading.copyWith(font: font),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _LabelledSlider(
            label: l10n.textSize,
            icon: Icons.format_size_rounded,
            value: reading.size,
            min: ReadingPreferences.minSize,
            max: ReadingPreferences.maxSize,
            divisions: 14,
            onChanged: (value) => cubit.updateReading(
              (reading) => reading.copyWith(size: value),
            ),
          ),
          _LabelledSlider(
            label: l10n.lineSpacing,
            icon: Icons.format_line_spacing_rounded,
            value: reading.lineHeight,
            min: ReadingPreferences.minLineHeight,
            max: ReadingPreferences.maxLineHeight,
            divisions: 15,
            onChanged: (value) => cubit.updateReading(
              (reading) => reading.copyWith(lineHeight: value),
            ),
          ),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xs,
            ),
            title: Text(l10n.justifyText),
            value: reading.isJustified,
            onChanged: (value) => cubit.updateReading(
              (reading) => reading.copyWith(isJustified: value),
            ),
          ),
        ],
      ),
    );
  }
}

class _LabelledSlider extends StatelessWidget {
  const _LabelledSlider({
    required this.label,
    required this.icon,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String label;
  final IconData icon;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Tooltip(
        message: label,
        child: Icon(
          icon,
          size: 20,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      Expanded(
        child: Semantics(
          label: label,
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            onChanged: onChanged,
          ),
        ),
      ),
    ],
  );
}

class _ThemeSwatch extends StatelessWidget {
  const _ThemeSwatch({
    required this.theme,
    required this.isSelected,
    required this.onTap,
  });

  final ReadingTheme theme;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final colors = Theme.of(context).colorScheme;
    final label = switch (theme) {
      ReadingTheme.system => l10n.themeSystem,
      ReadingTheme.light => l10n.themeLight,
      ReadingTheme.sepia => l10n.themeSepia,
      ReadingTheme.dark => l10n.themeDark,
      ReadingTheme.black => l10n.themeBlack,
    };
    final palette = theme.palette;
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        onTap: onTap,
        radius: 40,
        child: Column(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: palette?.surface,
                // Half and half for the one that follows the device.
                gradient: palette == null
                    ? LinearGradient(
                        colors: [
                          AppPalette.light.surface,
                          AppPalette.light.surface,
                          AppPalette.dark.surface,
                          AppPalette.dark.surface,
                        ],
                        stops: const [0, 0.5, 0.5, 1],
                      )
                    : null,
                border: Border.all(
                  color: isSelected ? colors.primary : colors.outlineVariant,
                  width: isSelected ? 2.5 : 1,
                ),
              ),
              child: palette == null
                  ? null
                  : Text(
                      'Aa',
                      style: TextStyle(
                        fontFamily: AppTypography.displayFamily,
                        fontSize: 17,
                        color: palette.text,
                      ),
                    ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}
