import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/app/view/start_failure_app.dart';

void main() {
  testWidgets('erases only once that is confirmed', (tester) async {
    var retries = 0;
    var erasures = 0;
    await tester.pumpWidget(
      StartFailureApp(
        onRetry: () async => retries++,
        onErase: () async => erasures++,
      ),
    );
    await tester.tap(find.text('Try again'));
    expect(retries, 1);

    await tester.tap(find.text('Erase and start over'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(erasures, 0);

    await tester.tap(find.text('Erase and start over'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Erase and start over').last);
    await tester.pumpAndSettle();
    expect(erasures, 1);
  });
}
