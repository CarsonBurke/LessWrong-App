import 'package:flutter/material.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/post/post.dart';

class App extends StatelessWidget {
  const App({super.key});

  static const _bodyFont = 'ETBookRoman';

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: Colors.white,
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.black,
          primary: Colors.black,
          surface: Colors.white,
          onSurface: Colors.black,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Colors.black,
          elevation: 0,
          scrolledUnderElevation: 0.5,
          surfaceTintColor: Colors.transparent,
        ),
        textTheme: const TextTheme(
          headlineMedium: TextStyle(
            fontFamily: _bodyFont,
            fontWeight: FontWeight.bold,
            color: Colors.black,
          ),
          titleMedium: TextStyle(
            fontFamily: _bodyFont,
            color: Color(0xFF727272),
          ),
          bodyLarge: TextStyle(
            fontFamily: _bodyFont,
            color: Color(0xFF333333),
            height: 1.6,
          ),
          bodyMedium: TextStyle(
            fontFamily: _bodyFont,
            color: Color(0xFF333333),
          ),
          bodySmall: TextStyle(
            fontFamily: _bodyFont,
            color: Color(0xFF727272),
          ),
          labelMedium: TextStyle(
            fontFamily: _bodyFont,
            color: Color(0xFF727272),
          ),
        ),
        dividerTheme: const DividerThemeData(
          color: Color(0xFFE0E0E0),
          thickness: 0.5,
        ),
        chipTheme: const ChipThemeData(
          backgroundColor: Color(0xFFF5F5F5),
          side: BorderSide.none,
          labelStyle: TextStyle(
            fontFamily: _bodyFont,
            color: Color(0xFF333333),
            fontSize: 13,
          ),
        ),
        listTileTheme: const ListTileThemeData(
          contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        ),
        progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: Color(0xFF588F27),
        ),
      ),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const PostsListPage(),
    );
  }
}
