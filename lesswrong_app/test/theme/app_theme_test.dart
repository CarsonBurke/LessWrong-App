import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/theme/theme.dart';

void main() {
  group('AppTheme', () {
    test('exposes matching light and dark brightnesses', () {
      expect(AppTheme.light.brightness, Brightness.light);
      expect(AppTheme.dark.brightness, Brightness.dark);
    });

    test('keeps the brand accent identical across brightnesses', () {
      expect(AppTheme.light.colorScheme.primary, AppColors.accent);
      expect(AppTheme.dark.colorScheme.primary, AppColors.accent);
    });

    test('paints the scaffold with the scheme surface', () {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        expect(theme.scaffoldBackgroundColor, theme.colorScheme.surface);
      }
    });

    test('applies the serif family across the type scale', () {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        for (final style in [
          theme.textTheme.headlineMedium,
          theme.textTheme.titleMedium,
          theme.textTheme.bodyLarge,
          theme.textTheme.bodySmall,
          theme.textTheme.labelSmall,
        ]) {
          expect(style?.fontFamily, AppTypography.fontFamily);
        }
      }
    });

    test('gives every text slot a colour, so widgets need not', () {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        expect(theme.textTheme.bodyLarge?.color, isNotNull);
        expect(theme.textTheme.bodySmall?.color, isNotNull);
        expect(theme.textTheme.labelSmall?.color, isNotNull);
      }
    });

    test('distinguishes muted from faint metadata text', () {
      for (final theme in [AppTheme.light, AppTheme.dark]) {
        expect(
          theme.textTheme.bodySmall?.color,
          isNot(theme.textTheme.labelSmall?.color),
        );
      }
    });

    test('is cached, so ThemeData identity is stable across rebuilds', () {
      expect(identical(AppTheme.light, AppTheme.light), isTrue);
      expect(identical(AppTheme.dark, AppTheme.dark), isTrue);
    });
  });
}
