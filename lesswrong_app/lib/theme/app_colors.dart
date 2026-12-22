import 'package:material_ui/material_ui.dart';

/// The raw colours of one theme.
///
/// These are the only places a hex literal should appear. Widgets read colours
/// from [ColorScheme] instead, so every theme is handled for free. Text and
/// link colours all have at least 4.5:1 contrast on their backgrounds.
@immutable
class AppPalette {
  const AppPalette({
    required this.brightness,
    required this.surface,
    required this.surfaceLow,
    required this.surfaceMid,
    required this.surfaceHigh,
    required this.text,
    required this.muted,
    required this.faint,
    required this.outline,
    required this.accent,
    required this.onAccent,
    required this.accentContainer,
    required this.error,
    required this.warm,
  });

  /// Ink on paper: warm, not blue-white.
  static const light = AppPalette(
    brightness: Brightness.light,
    surface: Color(0xFFFBF9F4),
    surfaceLow: Color(0xFFF6F2EA),
    surfaceMid: Color(0xFFF1ECE1),
    surfaceHigh: Color(0xFFEDE8DC),
    text: Color(0xFF2B2A27),
    muted: Color(0xFF66625A),
    faint: Color(0xFF767065),
    outline: Color(0xFFDDD6C8),
    accent: Color(0xFF3F6F1C),
    onAccent: Color(0xFFFFFFFF),
    accentContainer: Color(0xFFDFE9CF),
    error: Color(0xFFA3341F),
    warm: Color(0xFFF2DFA8),
  );

  static const sepia = AppPalette(
    brightness: Brightness.light,
    surface: Color(0xFFF4EAD5),
    surfaceLow: Color(0xFFEFE3CB),
    surfaceMid: Color(0xFFEADDC2),
    surfaceHigh: Color(0xFFE4D6B8),
    text: Color(0xFF40331F),
    muted: Color(0xFF6A5A41),
    faint: Color(0xFF756448),
    outline: Color(0xFFD5C5A3),
    accent: Color(0xFF4A661A),
    onAccent: Color(0xFFFFFFFF),
    accentContainer: Color(0xFFD6DDB4),
    error: Color(0xFF96331C),
    warm: Color(0xFFECCF85),
  );

  static const dark = AppPalette(
    brightness: Brightness.dark,
    surface: Color(0xFF171614),
    surfaceLow: Color(0xFF1D1C19),
    surfaceMid: Color(0xFF23211E),
    surfaceHigh: Color(0xFF2A2825),
    text: Color(0xFFDEDAD0),
    muted: Color(0xFFA8A398),
    faint: Color(0xFF8E897E),
    outline: Color(0xFF38352F),
    accent: Color(0xFFA3CB80),
    onAccent: Color(0xFF16240A),
    accentContainer: Color(0xFF2E3D20),
    error: Color(0xFFF2A893),
    warm: Color(0xFF5A4A1E),
  );

  /// True black, for OLED screens at night.
  static const black = AppPalette(
    brightness: Brightness.dark,
    surface: Color(0xFF000000),
    surfaceLow: Color(0xFF0D0C0B),
    surfaceMid: Color(0xFF141312),
    surfaceHigh: Color(0xFF1B1A18),
    text: Color(0xFFD6D2C8),
    muted: Color(0xFFA29D92),
    faint: Color(0xFF8A857A),
    outline: Color(0xFF2B2926),
    accent: Color(0xFFA3CB80),
    onAccent: Color(0xFF16240A),
    accentContainer: Color(0xFF243018),
    error: Color(0xFFF2A893),
    warm: Color(0xFF4C3E18),
  );

  /// LessWrong's signature green, for the mark itself rather than for text.
  static const brand = Color(0xFF588F27);

  final Brightness brightness;
  final Color surface;
  final Color surfaceLow;
  final Color surfaceMid;
  final Color surfaceHigh;
  final Color text;
  final Color muted;
  final Color faint;
  final Color outline;
  final Color accent;
  final Color onAccent;
  final Color accentContainer;
  final Color error;

  /// Highlighter yellow: search matches, passages being read aloud.
  final Color warm;

  ColorScheme get colorScheme =>
      ColorScheme.fromSeed(seedColor: accent, brightness: brightness).copyWith(
        primary: accent,
        onPrimary: onAccent,
        primaryContainer: accentContainer,
        onPrimaryContainer: text,
        secondary: accent,
        onSecondary: onAccent,
        secondaryContainer: accentContainer,
        onSecondaryContainer: text,
        tertiaryContainer: warm,
        onTertiaryContainer: text,
        surface: surface,
        onSurface: text,
        onSurfaceVariant: muted,
        surfaceContainerLowest: surface,
        surfaceContainerLow: surfaceLow,
        surfaceContainer: surfaceMid,
        surfaceContainerHigh: surfaceHigh,
        surfaceContainerHighest: surfaceHigh,
        surfaceTint: Colors.transparent,
        outline: faint,
        outlineVariant: outline,
        error: error,
        inverseSurface: text,
        onInverseSurface: surface,
        inversePrimary: accentContainer,
      );
}
