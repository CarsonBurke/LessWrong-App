import 'package:flutter/material.dart';
import 'package:lesswrong_app/theme/app_colors.dart';

/// Type scale for the app, built on ET Book — the serif LessWrong itself uses.
abstract final class AppTypography {
  /// The bundled serif family. Referenced through [TextTheme] rather than
  /// being hardcoded at call sites.
  static const fontFamily = 'ETBookRoman';

  /// Builds the full [TextTheme] for [brightness].
  ///
  /// Slot conventions used across the app:
  ///
  /// * `headlineMedium` — post titles.
  /// * `titleMedium` — list item titles and section headers.
  /// * `bodyLarge` — long-form post body.
  /// * `bodyMedium` — comment body.
  /// * `bodySmall` — muted metadata (author, karma, counts).
  /// * `labelSmall` — faint metadata (timestamps).
  static TextTheme textTheme(Brightness brightness) {
    final isLight = brightness == Brightness.light;
    final onSurface = isLight
        ? AppColors.lightOnSurface
        : AppColors.darkOnSurface;
    final body = isLight ? AppColors.lightBody : AppColors.darkBody;
    final muted = isLight ? AppColors.lightMuted : AppColors.darkMuted;
    final faint = isLight ? AppColors.lightFaint : AppColors.darkFaint;

    final typography = Typography.material2021();
    final base = typography.englishLike
        .merge(isLight ? typography.black : typography.white)
        .apply(
          fontFamily: fontFamily,
          bodyColor: body,
          displayColor: onSurface,
        );

    return base.copyWith(
      headlineMedium: base.headlineMedium?.copyWith(
        fontSize: 28,
        height: 1.25,
        fontWeight: FontWeight.bold,
        color: onSurface,
      ),
      headlineSmall: base.headlineSmall?.copyWith(
        fontSize: 22,
        fontWeight: FontWeight.bold,
        color: onSurface,
      ),
      titleLarge: base.titleLarge?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.bold,
        color: onSurface,
      ),
      titleMedium: base.titleMedium?.copyWith(
        fontSize: 17,
        height: 1.3,
        fontWeight: FontWeight.w500,
        color: onSurface,
      ),
      titleSmall: base.titleSmall?.copyWith(
        fontSize: 14,
        fontWeight: FontWeight.bold,
        color: onSurface,
      ),
      bodyLarge: base.bodyLarge?.copyWith(fontSize: 17, height: 1.7),
      bodyMedium: base.bodyMedium?.copyWith(fontSize: 15, height: 1.5),
      bodySmall: base.bodySmall?.copyWith(fontSize: 13, color: muted),
      labelLarge: base.labelLarge?.copyWith(fontSize: 15, color: onSurface),
      labelMedium: base.labelMedium?.copyWith(fontSize: 13, color: muted),
      labelSmall: base.labelSmall?.copyWith(fontSize: 12, color: faint),
    );
  }
}
