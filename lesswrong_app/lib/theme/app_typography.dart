import 'package:lesswrong_app/theme/app_colors.dart';
import 'package:material_ui/material_ui.dart';

/// Type scale for the interface.
///
/// Two families with distinct jobs: Inter for controls and metadata, which
/// must stay legible when small, and ET Book, the serif LessWrong itself uses,
/// for anything with a title. Long-form text is styled by `ContentTheme`,
/// because the reader chooses its font and size.
abstract final class AppTypography {
  static const interfaceFamily = 'Inter';
  static const displayFamily = 'ETBook';
  static const codeFamily = 'JetBrainsMono';

  /// Slot conventions used across the app:
  ///
  /// * `headlineMedium` — the title of an open post.
  /// * `headlineSmall` — page and sheet titles.
  /// * `titleLarge` — app bar titles.
  /// * `titleMedium` — list item titles.
  /// * `titleSmall` — section headers.
  /// * `bodyMedium` — interface text.
  /// * `bodySmall` — muted metadata (author, karma, counts).
  /// * `labelLarge` — buttons.
  /// * `labelSmall` — faint metadata (timestamps).
  static TextTheme textTheme(AppPalette palette) {
    TextStyle display(double size, double height, [FontWeight? weight]) =>
        TextStyle(
          fontFamily: displayFamily,
          fontSize: size,
          height: height,
          fontWeight: weight ?? FontWeight.w600,
          color: palette.text,
          leadingDistribution: TextLeadingDistribution.even,
        );
    TextStyle text(
      double size,
      double height, {
      FontWeight weight = FontWeight.w400,
      Color? color,
    }) => TextStyle(
      fontFamily: interfaceFamily,
      fontSize: size,
      height: height,
      fontWeight: weight,
      // Inter is a variable font; the axis has to be driven explicitly.
      fontVariations: [FontVariation.weight(weight.value.toDouble())],
      color: color ?? palette.text,
      leadingDistribution: TextLeadingDistribution.even,
    );

    return TextTheme(
      displayLarge: display(48, 1.1),
      displayMedium: display(40, 1.12),
      displaySmall: display(34, 1.15),
      headlineLarge: display(32, 1.18),
      headlineMedium: display(29, 1.2),
      headlineSmall: display(23, 1.25),
      titleLarge: display(21, 1.25),
      titleMedium: display(18.5, 1.28),
      titleSmall: text(13, 1.35, weight: FontWeight.w600),
      bodyLarge: text(16, 1.5),
      bodyMedium: text(14.5, 1.5),
      bodySmall: text(12.5, 1.4, color: palette.muted),
      labelLarge: text(14.5, 1.3, weight: FontWeight.w600),
      labelMedium: text(12.5, 1.3, weight: FontWeight.w500),
      labelSmall: text(11.5, 1.3, color: palette.faint),
    );
  }
}
