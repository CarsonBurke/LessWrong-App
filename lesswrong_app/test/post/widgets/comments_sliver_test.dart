import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/post/models/models.dart';
import 'package:lesswrong_app/post/repository/post_repository_exception.dart';
import 'package:lesswrong_app/post/widgets/comment_tile.dart';
import 'package:lesswrong_app/post/widgets/comments_sliver.dart';
import 'package:lesswrong_app/widgets/widgets.dart';

import '../../helpers/helpers.dart';

void main() {
  group('CommentsSliver', () {
    final threads = buildCommentThreads([
      buildComment(id: 'root', authorName: 'Root author'),
      buildComment(
        id: 'reply',
        authorName: 'Replier',
        parentCommentId: 'root',
      ),
      buildComment(id: 'other', authorName: 'Someone else'),
    ]);

    Widget subject({
      List<ThreadedComment>? items,
      bool isLoading = false,
      bool isLoadingMore = false,
      bool hasMore = false,
      PostRepositoryException? error,
      int totalCount = 3,
      VoidCallback? onLoadMore,
      VoidCallback? onRetry,
    }) {
      return CommentsSliver(
        threads: items ?? threads,
        totalCount: totalCount,
        isLoading: isLoading,
        isLoadingMore: isLoadingMore,
        hasMore: hasMore,
        error: error,
        onLoadMore: onLoadMore ?? () {},
        onRetry: onRetry ?? () {},
      );
    }

    testWidgets('renders every comment in thread order', (tester) async {
      await tester.pumpAppSliver(subject());

      expect(find.byType(CommentTile), findsNWidgets(3));
      expect(find.text('Comments'), findsOneWidget);
    });

    testWidgets('collapsing a comment hides its replies', (tester) async {
      await tester.pumpAppSliver(subject());

      expect(find.text('Replier'), findsOneWidget);

      await tester.tap(find.text('Root author'));
      await tester.pumpAndSettle();

      expect(find.text('Replier'), findsNothing);
      expect(find.text('1 reply hidden'), findsOneWidget);
      // Sibling threads are unaffected.
      expect(find.text('Someone else'), findsOneWidget);
    });

    testWidgets('expanding restores the replies', (tester) async {
      await tester.pumpAppSliver(subject());

      await tester.tap(find.text('Root author'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Root author'));
      await tester.pumpAndSettle();

      expect(find.text('Replier'), findsOneWidget);
      expect(find.text('1 reply hidden'), findsNothing);
    });

    testWidgets('a comment with no replies is not collapsible', (
      tester,
    ) async {
      await tester.pumpAppSliver(subject());

      await tester.tap(find.text('Someone else'));
      await tester.pumpAndSettle();

      expect(find.byType(CommentTile), findsNWidgets(3));
    });

    testWidgets('shows an empty message when there are no comments', (
      tester,
    ) async {
      await tester.pumpAppSliver(subject(items: const []));

      expect(find.text('No comments yet.'), findsOneWidget);
      expect(find.byType(CommentTile), findsNothing);
    });

    testWidgets('shows progress while the first page loads', (tester) async {
      await tester.pumpAppSliver(
        subject(items: const [], isLoading: true),
      );

      expect(find.byType(LoadingFooter), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('No comments yet.'), findsNothing);
    });

    testWidgets('shows an initial failure and retries it', (tester) async {
      var retryCalls = 0;
      await tester.pumpAppSliver(
        subject(
          items: const [],
          error: NetworkException('offline', StackTrace.current),
          onRetry: () => retryCalls++,
        ),
      );

      expect(find.text('No comments yet.'), findsNothing);
      expect(
        find.text(
          'Could not reach LessWrong. Check your connection and try again.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Try again'));
      expect(retryCalls, 1);
    });

    testWidgets('offers a load-more button with progress counts', (
      tester,
    ) async {
      var loadMoreCalls = 0;
      await tester.pumpAppSliver(
        subject(
          hasMore: true,
          totalCount: 12,
          onLoadMore: () => loadMoreCalls++,
        ),
      );

      final button = find.text('Load more comments (3/12)');
      expect(button, findsOneWidget);

      await tester.tap(button);
      expect(loadMoreCalls, 1);
    });

    testWidgets('swaps the load-more button for progress while paging', (
      tester,
    ) async {
      await tester.pumpAppSliver(subject(hasMore: true, isLoadingMore: true));

      expect(find.textContaining('Load more comments'), findsNothing);
      expect(find.byType(LoadingFooter), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });
}
