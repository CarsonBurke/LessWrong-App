import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/app/cubit/theme_cubit.dart';

void main() {
  group('ThemeCubit', () {
    test('follows the system theme by default', () {
      expect(ThemeCubit().state, ThemeMode.system);
    });

    blocTest<ThemeCubit, ThemeMode>(
      'cycles system to light to dark and back',
      build: ThemeCubit.new,
      act: (cubit) => cubit
        ..toggle()
        ..toggle()
        ..toggle(),
      expect: () => [ThemeMode.light, ThemeMode.dark, ThemeMode.system],
    );

    blocTest<ThemeCubit, ThemeMode>(
      'sets a mode directly',
      build: ThemeCubit.new,
      act: (cubit) => cubit.setThemeMode(ThemeMode.dark),
      expect: () => [ThemeMode.dark],
    );
  });
}
