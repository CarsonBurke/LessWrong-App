import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/widgets/sideways_scroll.dart';

void main() {
  testWidgets('shows that it scrolls, not that something in it does', (
    tester,
  ) async {
    const outer = Key('outer');
    const inner = Key('inner');
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: SidewaysScroll(
          key: outer,
          child: SizedBox(
            width: 300,
            child: SidewaysScroll(
              key: inner,
              child: SizedBox(width: 2000, height: 50),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    Finder fadesIn(Key key) => find.descendant(
      of: find.byKey(key),
      matching: find.byType(ShaderMask),
    );
    expect(fadesIn(inner), findsOneWidget);
    expect(fadesIn(outer), findsOneWidget, reason: 'that of the inner one');

    await tester.drag(find.byKey(inner), const Offset(-80, 0));
    await tester.pump();
    expect(fadesIn(inner), findsOneWidget);
    expect(fadesIn(outer), findsOneWidget, reason: 'that of the inner one');
  });
}
