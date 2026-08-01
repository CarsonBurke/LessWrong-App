import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/post/widgets/post_search_delegate.dart';

import '../../helpers/helpers.dart';

void main() {
  group('PostSearchDelegate', () {
    late AppLocalizations l10n;

    setUp(() async {
      l10n = await AppLocalizations.delegate.load(const Locale('en'));
    });

    /// Opens search from a real route so the delegate's result can be read.
    Future<void> openSearch(
      WidgetTester tester, {
      String initialQuery = '',
      void Function(String?)? onResult,
    }) async {
      await tester.pumpApp(
        Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                final query = await showSearch<String?>(
                  context: context,
                  delegate: PostSearchDelegate(l10n: l10n),
                  query: initialQuery,
                );
                onResult?.call(query);
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('prompts for a query before anything is typed', (
      tester,
    ) async {
      await openSearch(tester);

      expect(
        find.text('Search for posts by title or content'),
        findsOneWidget,
      );
      expect(find.text('Search LessWrong…'), findsOneWidget);
    });

    testWidgets('starts from the query already applied to the feed', (
      tester,
    ) async {
      await openSearch(tester, initialQuery: 'alignment');

      expect(find.text('Search for “alignment”'), findsOneWidget);
    });

    testWidgets('returns the query when a suggestion is tapped', (
      tester,
    ) async {
      String? result;
      await openSearch(tester, onResult: (value) => result = value);

      await tester.enterText(find.byType(TextField), 'acausal trade');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Search for “acausal trade”'));
      await tester.pumpAndSettle();

      expect(result, 'acausal trade');
    });

    testWidgets('returns the query when the field is submitted', (
      tester,
    ) async {
      String? result;
      await openSearch(tester, onResult: (value) => result = value);

      await tester.enterText(find.byType(TextField), 'decision theory');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pumpAndSettle();

      expect(result, 'decision theory');
    });

    testWidgets('clearing the field returns to the prompt', (tester) async {
      await openSearch(tester, initialQuery: 'alignment');

      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();

      expect(
        find.text('Search for posts by title or content'),
        findsOneWidget,
      );
    });

    testWidgets('backing out returns nothing so the feed is untouched', (
      tester,
    ) async {
      var called = false;
      String? result;
      await openSearch(
        tester,
        initialQuery: 'alignment',
        onResult: (value) {
          called = true;
          result = value;
        },
      );

      await tester.tap(find.byType(BackButtonIcon));
      await tester.pumpAndSettle();

      expect(called, isTrue);
      expect(result, isNull);
    });
  });
}
