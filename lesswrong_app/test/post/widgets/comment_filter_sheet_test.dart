import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/post/widgets/comment_filter_sheet.dart';

import '../../helpers/helpers.dart';

void main() {
  group('CommentFilterSheet', () {
    /// Opens the sheet from a real route so its pop value can be observed.
    Future<void> openSheet(
      WidgetTester tester, {
      required int initialValue,
      void Function(int?)? onResult,
    }) async {
      await tester.pumpApp(
        Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () async {
                final selected = await CommentFilterSheet.show(
                  context,
                  initialValue: initialValue,
                );
                onResult?.call(selected);
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('opens on the currently applied threshold', (tester) async {
      await openSheet(tester, initialValue: 25);

      expect(find.text('Minimum comments'), findsOneWidget);
      expect(find.text('25+ comments'), findsWidgets);
    });

    testWidgets('describes zero as no restriction', (tester) async {
      await openSheet(tester, initialValue: 0);

      expect(find.text('Any number of comments'), findsWidgets);
    });

    testWidgets('falls back to the lowest option for an unknown value', (
      tester,
    ) async {
      await openSheet(tester, initialValue: 7);

      expect(find.text('Any number of comments'), findsWidgets);
    });

    testWidgets('pops the chosen threshold when applied', (tester) async {
      int? result;
      await openSheet(
        tester,
        initialValue: 0,
        onResult: (value) => result = value,
      );

      await tester.drag(find.byType(Slider), const Offset(500, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Apply'));
      await tester.pumpAndSettle();

      expect(result, CommentFilterSheet.options.last);
    });

    testWidgets('pops nothing when dismissed without applying', (
      tester,
    ) async {
      var called = false;
      int? result;
      await openSheet(
        tester,
        initialValue: 25,
        onResult: (value) {
          called = true;
          result = value;
        },
      );

      await tester.tapAt(const Offset(400, 20));
      await tester.pumpAndSettle();

      expect(called, isTrue);
      expect(result, isNull);
    });

    test('offers an ascending set of thresholds starting at zero', () {
      expect(CommentFilterSheet.options.first, 0);
      expect(
        CommentFilterSheet.options,
        orderedEquals(List.of(CommentFilterSheet.options)..sort()),
      );
    });
  });
}
