import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/injection.dart';
import 'package:lesswrong_app/storage/storage.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';
import '../support/fake_site.dart';

/// Paragraphs of very different lengths, so that estimates are off.
final String _post = [
  for (var index = 0; index < 120; index++)
    '<p>Paragraph $index. ${'words and more words ' * (index % 7 == 0 ? 60 : index % 5 + 1)}</p>',
].join();

void main() {
  setUpAll(loadAppFonts);

  testWidgets('looking in on a post again does not count as reading', (
    tester,
  ) async {
    const id = 'aaaaaaaaaaaaaaaaa';
    tester.view
      ..physicalSize = const Size(1080, 2400)
      ..devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.startApp(
      FakeSite(overrides: {'Revision.html': _post, 'Post._id': id}),
    );
    await tester.go('/posts/$id/a-post');
    for (var fling = 0; fling < 4; fling++) {
      await tester.fling(
        find.byType(CustomScrollView).last,
        const Offset(0, -600),
        3000,
      );
      await tester.settle(12);
    }
    final positions = <ReadingPosition>[];
    for (var visit = 0; visit < 4; visit++) {
      await tester.go('/bookmarks');
      final reading = (await tester.runAsync(
        () => getIt<ReadingStore>().history(),
      ))!.first;
      positions.add(reading.position);
      await tester.go('/posts/$id/a-post');
    }
    for (final position in positions.skip(1)) {
      expect(position.block, positions.first.block);
      expect(position.alignment, closeTo(positions.first.alignment, 0.02));
      expect(position.fraction, closeTo(positions.first.fraction, 0.005));
    }
    await tester.stopApp();
  });
}
