import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/widgets.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Iterable<CompassMarkPainter> painters(WidgetTester tester) => tester
      .widgetList<CustomPaint>(
        find.descendant(
          of: find.byType(BrandedProgressIndicator),
          matching: find.byType(CustomPaint),
        ),
      )
      .map((paint) => paint.painter)
      .whereType<CompassMarkPainter>();

  Rect fillClip(WidgetTester tester) => tester
      .widgetList<ClipRect>(find.byType(ClipRect))
      .singleWhere((clip) => clip.clipper != null)
      .clipper!
      .getClip(const Size.square(52));

  double pulseScale(WidgetTester tester) => tester
      .widgetList<Transform>(find.byType(Transform))
      .map((transform) => transform.transform.storage.first)
      .firstWhere((scale) => scale < 1.2);

  Future<void> pump(
    WidgetTester tester, {
    double? progress,
    AppPalette palette = AppPalette.light,
  }) => tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.build(palette),
      home: Center(child: BrandedProgressIndicator(progress: progress)),
    ),
  );

  testWidgets('draws a vector compass that fills and pulses', (tester) async {
    await pump(tester);

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.descendant(
        of: find.byType(BrandedProgressIndicator),
        matching: find.byType(Image),
      ),
      findsNothing,
    );
    expect(painters(tester), hasLength(2));
    expect(
      painters(tester).map((painter) => painter.light),
      contains(AppPalette.brand),
    );

    final initialClip = fillClip(tester);
    final initialScale = pulseScale(tester);
    await tester.pump(const Duration(milliseconds: 800));

    expect(fillClip(tester).height, greaterThan(initialClip.height));
    expect(pulseScale(tester), greaterThan(initialScale));
  });

  testWidgets('pins the fill to an explicit progress without pulsing', (
    tester,
  ) async {
    await pump(tester, progress: 0.5);

    final initialClip = fillClip(tester);
    expect(initialClip.height, moreOrLessEquals(26));
    expect(pulseScale(tester), 1.0);

    await tester.pump(const Duration(milliseconds: 800));
    expect(fillClip(tester).height, initialClip.height);
    expect(pulseScale(tester), 1.0);
  });

  testWidgets('keeps the mark visible in dark mode', (tester) async {
    await pump(tester, palette: AppPalette.dark);

    final darkModePainters = painters(tester).toList();
    expect(darkModePainters, hasLength(2));
    expect(
      darkModePainters.map((painter) => painter.light),
      contains(
        isA<Color>().having(
          (color) => color.computeLuminance(),
          'luminance',
          greaterThan(0.6),
        ),
      ),
    );
  });
}
