import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';

extension PumpApp on WidgetTester {
  /// Pumps [widget] inside a [MaterialApp] configured like the real app, so
  /// widget tests exercise the production theme and localizations.
  Future<void> pumpApp(
    Widget widget, {
    ThemeMode themeMode = ThemeMode.light,
    Locale locale = const Locale('en'),
  }) {
    return pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: themeMode,
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: widget,
      ),
    );
  }

  /// Pumps [sliver] inside a scroll view, for widgets that are slivers.
  Future<void> pumpAppSliver(
    Widget sliver, {
    ThemeMode themeMode = ThemeMode.light,
  }) {
    return pumpApp(
      Scaffold(body: CustomScrollView(slivers: [sliver])),
      themeMode: themeMode,
    );
  }
}
