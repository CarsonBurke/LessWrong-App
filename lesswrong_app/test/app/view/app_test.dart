import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/app/app.dart';
import 'package:lesswrong_app/app/cubit/theme_cubit.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/post/models/models.dart';
import 'package:lesswrong_app/post/repository/post_repository.dart';
import 'package:lesswrong_app/post/view/posts_list_page.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:mocktail/mocktail.dart';

class MockPostRepository extends Mock implements PostRepository {}

void main() {
  group('App', () {
    setUp(() async {
      final repository = MockPostRepository();
      when(
        () => repository.fetchPosts(
          limit: any(named: 'limit'),
          offset: any(named: 'offset'),
          view: any(named: 'view'),
        ),
      ).thenAnswer((_) async => const PostsPage.empty());

      await getIt.reset();
      getIt.registerSingleton<PostRepository>(repository);
    });

    tearDown(getIt.reset);

    testWidgets('renders the posts list as its home page', (tester) async {
      await tester.pumpWidget(const App());
      expect(find.byType(PostsListPage), findsOneWidget);
    });

    testWidgets('applies the light theme when light is selected', (
      tester,
    ) async {
      final themeCubit = ThemeCubit()..setThemeMode(ThemeMode.light);

      await tester.pumpWidget(
        BlocProvider.value(value: themeCubit, child: const AppView()),
      );

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeMode, ThemeMode.light);
      expect(app.theme, AppTheme.light);
      expect(app.darkTheme, AppTheme.dark);
    });

    testWidgets('follows the theme cubit', (tester) async {
      final themeCubit = ThemeCubit();

      await tester.pumpWidget(
        BlocProvider.value(value: themeCubit, child: const AppView()),
      );

      themeCubit.setThemeMode(ThemeMode.dark);
      await tester.pump();

      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.themeMode, ThemeMode.dark);
    });
  });
}
