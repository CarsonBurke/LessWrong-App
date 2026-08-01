import 'package:bloc/bloc.dart';
import 'package:flutter/material.dart';

/// Holds the appearance the user has chosen.
class ThemeCubit extends Cubit<ThemeMode> {
  ThemeCubit() : super(ThemeMode.system);

  /// Cycles system → light → dark → system.
  void toggle() => emit(switch (state) {
    ThemeMode.system => ThemeMode.light,
    ThemeMode.light => ThemeMode.dark,
    ThemeMode.dark => ThemeMode.system,
  });

  /// Selects [mode] directly.
  void setThemeMode(ThemeMode mode) => emit(mode);
}
