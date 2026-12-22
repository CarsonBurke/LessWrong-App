import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/content/widgets/selection_actions.dart';
import 'package:lesswrong_app/l10n/l10n.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final menu = find.byType(AdaptiveTextSelectionToolbar);
  final navigator = GlobalKey<NavigatorState>();

  Future<void> select(WidgetTester tester, {required int paragraphs}) async {
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: AppTheme.build(AppPalette.light),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SelectionActions(
            child: ListView.builder(
              itemCount: 80,
              itemBuilder: (_, index) => SizedBox(
                height: 60,
                child: Text('Paragraph$index of a rather long post'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final start = tester.getTopLeft(find.textContaining('Paragraph2 '));
    final gesture = await tester.startGesture(start + const Offset(20, 8));
    await tester.pump(const Duration(seconds: 1));
    await gesture.moveBy(Offset(0, 60.0 * paragraphs));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(menu, findsOneWidget);
  }

  testWidgets('the menu survives scrolling away from the selection', (
    tester,
  ) async {
    await select(tester, paragraphs: 5);
    final list = tester.state<ScrollableState>(find.byType(Scrollable).first);
    // One end goes out of reach before the other does.
    for (var offset = 0.0; offset < 1200; offset += 40) {
      list.position.jumpTo(offset);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'at $offset');
    }
  });

  testWidgets('the menu does not stay on top of the next page', (tester) async {
    await select(tester, paragraphs: 1);
    navigator.currentState!
        .push(MaterialPageRoute<void>(builder: (_) => const Scaffold()))
        .ignore();
    await tester.pumpAndSettle();
    expect(menu, findsNothing);
  });
}
