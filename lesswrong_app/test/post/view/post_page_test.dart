// Tests state the values they assert on, even when those match a
// fixture or API default, and verify() needs the exact argument list.
// ignore_for_file: avoid_redundant_argument_values

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/post/cubit/comments_cubit.dart';
import 'package:lesswrong_app/post/cubit/comments_state.dart';
import 'package:lesswrong_app/post/cubit/post_cubit.dart';
import 'package:lesswrong_app/post/cubit/post_state.dart';
import 'package:lesswrong_app/post/repository/post_repository_exception.dart';
import 'package:lesswrong_app/post/view/post_page.dart';
import 'package:lesswrong_app/post/widgets/comment_tile.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

class MockPostCubit extends MockCubit<PostState> implements PostCubit {}

class MockCommentsCubit extends MockCubit<CommentsState>
    implements CommentsCubit {}

void main() {
  group('PostView', () {
    late PostCubit postCubit;
    late CommentsCubit commentsCubit;

    setUp(() {
      postCubit = MockPostCubit();
      commentsCubit = MockCommentsCubit();
      when(() => commentsCubit.state).thenReturn(const CommentsState());
      when(() => postCubit.fetchPost(any())).thenAnswer((_) async {});
      when(() => commentsCubit.fetchComments()).thenAnswer((_) async {});
      when(() => commentsCubit.fetchMore()).thenAnswer((_) async {});
    });

    Future<void> pumpView(WidgetTester tester) {
      return tester.pumpApp(
        MultiBlocProvider(
          providers: [
            BlocProvider<PostCubit>.value(value: postCubit),
            BlocProvider<CommentsCubit>.value(value: commentsCubit),
          ],
          child: const PostView(postId: 'p1'),
        ),
      );
    }

    testWidgets('shows the branded compass while the post loads', (
      tester,
    ) async {
      when(() => postCubit.state).thenReturn(const PostState());

      await pumpView(tester);

      expect(find.byType(BrandedProgressIndicator), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('shows the post header and body once loaded', (tester) async {
      when(() => postCubit.state).thenReturn(
        PostState(
          status: PostStatus.success,
          post: buildPost(
            title: 'A careful argument',
            authorName: 'Author',
            baseScore: 42,
            voteCount: 7,
            commentCount: 3,
            wordCount: 500,
          ),
        ),
      );

      await pumpView(tester);
      await tester.pump();

      expect(find.text('A careful argument'), findsOneWidget);
      expect(find.textContaining('by Author'), findsOneWidget);
      expect(find.text('karma'), findsOneWidget);
      expect(find.text('words'), findsOneWidget);
    });

    testWidgets('offers a retry when the post fails to load', (tester) async {
      when(() => postCubit.state).thenReturn(
        PostState(
          status: PostStatus.failure,
          error: NetworkException('offline', StackTrace.current),
        ),
      );

      await pumpView(tester);

      expect(find.byType(AppErrorView), findsOneWidget);

      await tester.tap(find.text('Try again'));
      verify(() => postCubit.fetchPost('p1')).called(1);
    });

    testWidgets('notes when a post has no readable body', (tester) async {
      when(() => postCubit.state).thenReturn(
        PostState(
          status: PostStatus.success,
          post: buildPost(htmlContent: ''),
        ),
      );

      await pumpView(tester);
      await tester.pump();

      expect(
        find.text('This post has no readable content.'),
        findsOneWidget,
      );
    });

    testWidgets('renders comments below the post', (tester) async {
      when(() => postCubit.state).thenReturn(
        PostState(status: PostStatus.success, post: buildPost()),
      );
      when(() => commentsCubit.state).thenReturn(
        CommentsState(
          status: CommentsStatus.success,
          comments: [buildComment(authorName: 'Commenter')],
          totalCount: 1,
        ),
      );

      await pumpView(tester);
      await tester.pump();

      await tester.scrollUntilVisible(find.byType(CommentTile), 200);
      expect(find.text('Commenter'), findsOneWidget);
    });

    testWidgets('offers a retry when comments fail to load', (tester) async {
      when(() => postCubit.state).thenReturn(
        PostState(status: PostStatus.success, post: buildPost()),
      );
      when(() => commentsCubit.state).thenReturn(
        CommentsState(
          status: CommentsStatus.failure,
          error: NetworkException('offline', StackTrace.current),
        ),
      );

      await pumpView(tester);
      await tester.pump();
      final retryButton = find
          .widgetWithText(OutlinedButton, 'Try again')
          .first;
      await tester.drag(
        find.byType(CustomScrollView),
        const Offset(0, -500),
      );
      await tester.pumpAndSettle();

      expect(find.text('No comments yet.'), findsNothing);
      await tester.tap(retryButton);
      verify(() => commentsCubit.fetchComments()).called(1);
    });
  });

  group('PostPage.route', () {
    test('names the route after the post', () {
      final route = PostPage.route(postId: 'p1');
      expect(route.settings.name, '/posts/p1');
    });
  });
}
