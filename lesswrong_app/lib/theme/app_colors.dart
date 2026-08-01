import 'package:flutter/material.dart';

/// The raw colour palette for the app.
///
/// These are the only places a hex literal should appear. Widgets read colours
/// from [ColorScheme] instead, so that light and dark are handled for free.
abstract final class AppColors {
  /// LessWrong's signature green, used for links, indicators and the karma
  /// accent. Identical in both brightnesses so the brand reads consistently.
  static const accent = Color(0xFF588F27);

  static const onAccent = Color(0xFFFFFFFF);

  // ---------------------------------------------------------------- light
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurfaceContainer = Color(0xFFFAFAFA);
  static const lightSurfaceContainerHigh = Color(0xFFF5F5F5);
  static const lightOnSurface = Color(0xFF000000);

  /// Body copy: softer than pure black so long posts stay readable.
  static const lightBody = Color(0xFF333333);
  static const lightMuted = Color(0xFF727272);
  static const lightFaint = Color(0xFF999999);
  static const lightOutline = Color(0xFFE0E0E0);

  // ----------------------------------------------------------------- dark
  static const darkSurface = Color(0xFF121212);
  static const darkSurfaceContainer = Color(0xFF1E1E1E);
  static const darkSurfaceContainerHigh = Color(0xFF242424);
  static const darkOnSurface = Color(0xFFFFFFFF);
  static const darkBody = Color(0xFFDDDDDD);
  static const darkMuted = Color(0xFFAAAAAA);
  static const darkFaint = Color(0xFF888888);
  static const darkOutline = Color(0xFF333333);

  // ---------------------------------------------------------------- error
  static const lightError = Color(0xFFB3261E);
  static const darkError = Color(0xFFF2B8B5);
}
