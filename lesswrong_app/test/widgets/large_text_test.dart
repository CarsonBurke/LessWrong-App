import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/library/widgets/cover_image.dart';
import 'package:lesswrong_app/theme/theme.dart';
import 'package:lesswrong_app/widgets/choice_bar.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app_harness.dart';

/// Doubles small text and leaves large text alone, as Android does.
class _LargeText extends TextScaler {
  const _LargeText();

  @override
  double scale(double fontSize) => fontSize <= 16
      ? fontSize * 2
      : math.max(fontSize, 32 + (fontSize - 16) * 0.8);

  @override
  double get textScaleFactor => 2;
}

void main() {
  setUpAll(loadAppFonts);

  Future<void> show(
    WidgetTester tester,
    Widget child, {
    TextScaler textScaler = const _LargeText(),
  }) async {
    tester.view
      ..physicalSize = const Size(411, 890)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.build(AppPalette.light),
        home: MediaQuery(
          data: MediaQueryData(textScaler: textScaler),
          child: Scaffold(body: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('cards are tall enough for their text', (tester) async {
    await show(
      tester,
      CardRow(
        itemCount: 2,
        itemBuilder: (_, _) => CoverCard(
          title: 'A title that is long enough to take up two lines of text',
          subtitle: 'Somebody',
          progress: 0.5,
          onTap: () {},
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('chips are not cut off', (tester) async {
    await show(
      tester,
      Align(
        alignment: Alignment.topLeft,
        child: ChoiceBar(
          options: const ['One', 'Two'],
          selected: 'One',
          label: Text.new,
          onSelected: (_) {},
        ),
      ),
    );
    expect(
      tester.getSize(find.text('One')).height,
      lessThan(tester.getSize(find.byType(ChoiceBar<String>)).height),
    );
    expect(
      tester.getSize(find.byType(ChoiceChip).first).height,
      greaterThanOrEqualTo(tester.getSize(find.text('One')).height + 8),
    );
  });

  testWidgets('the chosen chip is in view', (tester) async {
    final options = [for (var i = 0; i < 12; i++) 'Option $i'];
    Widget bar(String selected) => Align(
      alignment: Alignment.topLeft,
      child: ChoiceBar(
        options: options,
        selected: selected,
        label: Text.new,
        onSelected: (_) {},
      ),
    );
    void expectInView(String option) {
      final chip = tester.getRect(find.widgetWithText(ChoiceChip, option));
      expect(chip.left, greaterThanOrEqualTo(0));
      expect(chip.right, lessThanOrEqualTo(411));
    }

    await show(tester, bar('Option 9'), textScaler: TextScaler.noScaling);
    expectInView('Option 9');
    await show(tester, bar('Option 0'), textScaler: TextScaler.noScaling);
    expectInView('Option 0');
    await show(tester, bar('Option 11'), textScaler: TextScaler.noScaling);
    expectInView('Option 11');
  });
}
