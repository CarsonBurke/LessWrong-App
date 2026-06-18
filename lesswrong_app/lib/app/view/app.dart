import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:lesswrong_app/app/cubit/theme_cubit.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/post/post.dart';

class App extends StatelessWidget {
  const App({super.key});

  static const _bodyFont = 'ETBookRoman';
  static const _accent = Color(0xFF588F27);

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => ThemeCubit(),
      child: BlocBuilder<ThemeCubit, ThemeMode>(
        builder: (context, themeMode) {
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
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              ),
              progressIndicatorTheme: const ProgressIndicatorThemeData(
                color: _accent,
              ),
              tabBarTheme: const TabBarThemeData(
                labelColor: Colors.black,
                unselectedLabelColor: Color(0xFF727272),
                indicatorColor: _accent,
                indicatorSize: TabBarIndicatorSize.label,
                labelStyle: TextStyle(
                  fontFamily: _bodyFont,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
                unselectedLabelStyle: TextStyle(
                  fontFamily: _bodyFont,
                  fontSize: 14,
                ),
                dividerHeight: 0.5,
                dividerColor: Color(0xFFE0E0E0),
              ),
            ),
            darkTheme: ThemeData(
              useMaterial3: true,
              brightness: Brightness.dark,
              scaffoldBackgroundColor: const Color(0xFF121212),
              colorScheme: ColorScheme.fromSeed(
                seedColor: Colors.white,
                brightness: Brightness.dark,
                primary: Colors.white,
                surface: const Color(0xFF121212),
                onSurface: Colors.white,
              ),
              appBarTheme: const AppBarTheme(
                backgroundColor: Color(0xFF121212),
                foregroundColor: Colors.white,
                elevation: 0,
                scrolledUnderElevation: 0.5,
                surfaceTintColor: Colors.transparent,
              ),
              textTheme: const TextTheme(
                headlineMedium: TextStyle(
                  fontFamily: _bodyFont,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
                titleMedium: TextStyle(
                  fontFamily: _bodyFont,
                  color: Color(0xFFAAAAAA),
                ),
                bodyLarge: TextStyle(
                  fontFamily: _bodyFont,
                  color: Color(0xFFDDDDDD),
                  height: 1.6,
                ),
                bodyMedium: TextStyle(
                  fontFamily: _bodyFont,
                  color: Color(0xFFDDDDDD),
                ),
                bodySmall: TextStyle(
                  fontFamily: _bodyFont,
                  color: Color(0xFFAAAAAA),
                ),
                labelMedium: TextStyle(
                  fontFamily: _bodyFont,
                  color: Color(0xFFAAAAAA),
                ),
              ),
              dividerTheme: const DividerThemeData(
                color: Color(0xFF333333),
                thickness: 0.5,
              ),
              chipTheme: const ChipThemeData(
                backgroundColor: Color(0xFF1E1E1E),
                side: BorderSide.none,
                labelStyle: TextStyle(
                  fontFamily: _bodyFont,
                  color: Color(0xFFDDDDDD),
                  fontSize: 13,
                ),
              ),
              listTileTheme: const ListTileThemeData(
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              ),
              progressIndicatorTheme: const ProgressIndicatorThemeData(
                color: _accent,
              ),
              tabBarTheme: const TabBarThemeData(
                labelColor: Colors.white,
                unselectedLabelColor: Color(0xFFAAAAAA),
                indicatorColor: _accent,
                indicatorSize: TabBarIndicatorSize.label,
                labelStyle: TextStyle(
                  fontFamily: _bodyFont,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
                unselectedLabelStyle: TextStyle(
                  fontFamily: _bodyFont,
                  fontSize: 14,
                ),
                dividerHeight: 0.5,
                dividerColor: Color(0xFF333333),
              ),
            ),
            themeMode: themeMode,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const PostsListPage(),
          );
        },
      ),
    );
  }
}
