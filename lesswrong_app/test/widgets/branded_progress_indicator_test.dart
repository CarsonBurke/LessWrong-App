import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/widgets/widgets.dart';

import '../helpers/helpers.dart';

void main() {
  testWidgets('fills and pulses the supplied compass mark', (tester) async {
    await tester.pumpApp(
      const Scaffold(body: Center(child: BrandedProgressIndicator())),
    );

    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(
      find.image(
        const AssetImage('assets/images/lesswrong_spinner_mark_black_dim.png'),
      ),
      findsOneWidget,
    );
    expect(
      find.image(
        const AssetImage('assets/images/lesswrong_spinner_mark_green.png'),
      ),
      findsOneWidget,
    );
    expect(find.byType(ColorFiltered), findsNothing);
    expect(find.byType(Opacity), findsNothing);

    Rect fillClip() => tester
        .widgetList<ClipRect>(find.byType(ClipRect))
        .singleWhere((clip) => clip.clipper != null)
        .clipper!
        .getClip(const Size.square(52));

    double pulseScale() => tester
        .widgetList<Transform>(find.byType(Transform))
        .map((transform) => transform.transform.storage.first)
        .firstWhere((scale) => scale < 1.2);

    final initialClip = fillClip();
    final initialScale = pulseScale();
    await tester.pump(const Duration(milliseconds: 800));

    expect(fillClip().height, greaterThan(initialClip.height));
    expect(pulseScale(), greaterThan(initialScale));
  });

  testWidgets('keeps the mark visible in dark mode', (tester) async {
    await tester.pumpApp(
      const Scaffold(body: Center(child: BrandedProgressIndicator())),
      themeMode: ThemeMode.dark,
    );

    expect(
      find.image(
        const AssetImage('assets/images/lesswrong_spinner_mark_white_dim.png'),
      ),
      findsOneWidget,
    );
    expect(
      find.image(
        const AssetImage('assets/images/lesswrong_spinner_mark_green.png'),
      ),
      findsOneWidget,
    );
    expect(find.byType(ColorFiltered), findsNothing);
    expect(find.byType(Opacity), findsNothing);
  });
}
