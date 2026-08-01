import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/app/cubit/theme_cubit.dart';
import 'package:lesswrong_app/post/cubit/posts_list_cubit.dart';
import 'package:lesswrong_app/post/cubit/posts_list_state.dart';
import 'package:lesswrong_app/post/repository/post_repository_exception.dart';
import 'package:lesswrong_app/post/view/posts_list_page.dart';
import 'package:lesswrong_app/post/widgets/post_list_tile.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

class MockPostsListCubit extends MockCubit<PostsListState>
    implements PostsListCubit {}

class MockThemeCubit extends MockCubit<ThemeMode> implements ThemeCubit {}

void main() {
  group('PostsListView', () {
    late PostsListCubit postsListCubit;
    late ThemeCubit themeCubit;

    setUpAll(() {
      registerFallbackValue(PostsView.enriched);
    });

    setUp(() {
      postsListCubit = MockPostsListCubit();
      themeCubit = MockThemeCubit();
      when(() => themeCubit.state).thenReturn(ThemeMode.light);
      when(() => postsListCubit.refresh()).thenAnswer((_) async {});
      when(() => postsListCubit.fetchPosts()).thenAnswer((_) async {});
      when(() => postsListCubit.fetchMore()).thenAnswer((_) async {});
    });

    Future<void> pumpView(WidgetTester tester, PostsListState state) {
      when(() => postsListCubit.state).thenReturn(state);
      return tester.pumpApp(
        MultiBlocProvider(
          providers: [
            BlocProvider<PostsListCubit>.value(value: postsListCubit),
            BlocProvider<ThemeCubit>.value(value: themeCubit),
          ],
          child: const PostsListView(),
        ),
      );
    }

    testWidgets('shows a spinner while the first page loads', (tester) async {
      await pumpView(tester, const PostsListState());

      expect(find.byType(BrandedProgressIndicator), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(PostListTile), findsNothing);
    });

    testWidgets('uses the branded compass while pull-to-refresh runs', (
      tester,
    ) async {
      final refresh = Completer<void>();
      when(() => postsListCubit.refresh()).thenAnswer((_) => refresh.future);
      await pumpView(
        tester,
        PostsListState(
          status: PostsListStatus.success,
          posts: [buildPost()],
          totalCount: 1,
        ),
      );

      final refreshState = tester.state<RefreshIndicatorState>(
        find.byType(RefreshIndicator),
      );
      final refreshFuture = refreshState.show();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(BrandedProgressIndicator), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      final displaced = tester.widget<AnimatedPadding>(
        find.byKey(const ValueKey('refresh-content-displacement')),
      );
      expect(
        displaced.padding.resolve(TextDirection.ltr).top,
        greaterThan(0),
      );
      verify(() => postsListCubit.refresh()).called(1);

      refresh.complete();
      await tester.pump(const Duration(seconds: 1));
      await refreshFuture;
      await tester.pumpAndSettle();
      expect(find.byType(BrandedProgressIndicator), findsNothing);
      final restored = tester.widget<AnimatedPadding>(
        find.byKey(const ValueKey('refresh-content-displacement')),
      );
      expect(restored.padding, EdgeInsets.zero);
    });

    testWidgets('moves the feed down with the pull gesture', (tester) async {
      await pumpView(
        tester,
        PostsListState(
          status: PostsListStatus.success,
          posts: [buildPost()],
          totalCount: 1,
        ),
      );
      final restingTop = tester.getTopLeft(find.byType(PostListTile)).dy;

      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(ListView)),
      );
      await gesture.moveBy(const Offset(0, 120));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 140));

      final displaced = tester.widget<AnimatedPadding>(
        find.byKey(const ValueKey('refresh-content-displacement')),
      );
      expect(
        displaced.padding.resolve(TextDirection.ltr).top,
        greaterThan(0),
      );
      expect(
        tester.getTopLeft(find.byType(PostListTile)).dy,
        greaterThan(restingTop),
      );

      await gesture.cancel();
      await tester.pump(const Duration(milliseconds: 400));
    });

    testWidgets('lists posts once loaded', (tester) async {
      await pumpView(
        tester,
        PostsListState(
          status: PostsListStatus.success,
          posts: [
            buildPost(id: '1', title: 'First post'),
            buildPost(id: '2', title: 'Second post'),
          ],
          totalCount: 2,
        ),
      );

      expect(find.byType(PostListTile), findsNWidgets(2));
      expect(find.text('First post'), findsOneWidget);
    });

    testWidgets('shows an error view with a retry action', (tester) async {
      await pumpView(
        tester,
        PostsListState(
          status: PostsListStatus.failure,
          error: NetworkException('offline', StackTrace.current),
        ),
      );

      expect(find.byType(AppErrorView), findsOneWidget);
      expect(find.text('Something went wrong'), findsOneWidget);
      expect(
        find.text(
          'Could not reach LessWrong. Check your connection and try again.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Try again'));
      verify(() => postsListCubit.fetchPosts()).called(1);
    });

    testWidgets('phrases a server failure differently', (tester) async {
      await pumpView(
        tester,
        PostsListState(
          status: PostsListStatus.failure,
          error: ServerException(500, 'HTTP 500', StackTrace.current),
        ),
      );

      expect(
        find.text('LessWrong returned an unexpected response.'),
        findsOneWidget,
      );
    });

    testWidgets('shows an empty state when a feed returns nothing', (
      tester,
    ) async {
      await pumpView(
        tester,
        const PostsListState(status: PostsListStatus.success),
      );

      expect(find.text('Nothing here yet'), findsOneWidget);
    });

    testWidgets('offers to load more when filters hide every post', (
      tester,
    ) async {
      await pumpView(
        tester,
        PostsListState(
          status: PostsListStatus.success,
          posts: [buildPost(id: '1', commentCount: 0)],
          totalCount: 50,
          minComments: 25,
        ),
      );

      expect(find.text('No matching posts'), findsOneWidget);

      await tester.tap(find.text('Load more posts'));
      verify(() => postsListCubit.fetchMore()).called(1);
    });

    testWidgets('shows active filter chips and clears them', (tester) async {
      when(() => postsListCubit.clearSearch()).thenAnswer((_) async {});
      when(() => postsListCubit.setMinComments(any())).thenReturn(null);

      await pumpView(
        tester,
        PostsListState(
          status: PostsListStatus.success,
          posts: [buildPost(id: '1', commentCount: 40)],
          totalCount: 1,
          searchQuery: 'alignment',
          minComments: 25,
        ),
      );

      expect(find.text('Search: alignment'), findsOneWidget);
      expect(find.text('25+ comments'), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.widgetWithText(Chip, 'Search: alignment'),
          matching: find.byIcon(Icons.close),
        ),
      );
      verify(() => postsListCubit.clearSearch()).called(1);
    });

    testWidgets('switching tabs asks the cubit for that feed', (tester) async {
      when(() => postsListCubit.setView(any())).thenAnswer((_) async {});

      await pumpView(
        tester,
        PostsListState(
          status: PostsListStatus.success,
          posts: [buildPost()],
          totalCount: 1,
        ),
      );

      await tester.tap(find.text('Curated'));
      await tester.pumpAndSettle();

      verify(() => postsListCubit.setView(PostsView.curated)).called(1);
    });

    testWidgets('the theme button cycles the app theme', (tester) async {
      when(() => themeCubit.toggle()).thenReturn(null);

      await pumpView(
        tester,
        PostsListState(
          status: PostsListStatus.success,
          posts: [buildPost()],
          totalCount: 1,
        ),
      );

      await tester.tap(find.byTooltip('Theme: light'));
      verify(() => themeCubit.toggle()).called(1);
    });

    testWidgets('reports a background failure without hiding the list', (
      tester,
    ) async {
      final failure = NetworkException('offline', StackTrace.current);
      final loaded = PostsListState(
        status: PostsListStatus.success,
        posts: [buildPost(title: 'Still here')],
        totalCount: 1,
      );

      whenListen(
        postsListCubit,
        Stream.value(loaded.copyWith(error: failure)),
        initialState: loaded,
      );

      await tester.pumpApp(
        MultiBlocProvider(
          providers: [
            BlocProvider<PostsListCubit>.value(value: postsListCubit),
            BlocProvider<ThemeCubit>.value(value: themeCubit),
          ],
          child: const PostsListView(),
        ),
      );
      await tester.pump();

      expect(find.text('Still here'), findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });
}
