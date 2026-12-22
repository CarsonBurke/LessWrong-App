import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lesswrong_app/widgets/sliver_steady_box.dart';

void main() {
  late ScrollController controller;

  Future<void> pump(WidgetTester tester, {double? notice}) => tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: CustomScrollView(
        controller: controller,
        slivers: [
          SliverMainAxisGroup(
            slivers: [
              SliverSteadyBox(
                child: notice == null ? null : SizedBox(height: notice),
              ),
              SliverList.builder(
                itemCount: 100,
                itemBuilder: (_, index) =>
                    SizedBox(height: 100, child: Text('$index')),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  setUp(() {
    controller = ScrollController();
    addTearDown(controller.dispose);
  });

  testWidgets('comes and goes without moving what is below', (tester) async {
    await pump(tester);
    controller.jumpTo(2050);
    await tester.pump();
    final before = tester.getTopLeft(find.text('22'));

    await pump(tester, notice: 44);
    expect(tester.getTopLeft(find.text('22')), before);
    await pump(tester, notice: 70);
    expect(tester.getTopLeft(find.text('22')), before);
    await pump(tester);
    expect(tester.getTopLeft(find.text('22')), before);
    expect(controller.offset, 2050);
  });

  testWidgets('is seen when it comes at the top', (tester) async {
    await pump(tester);
    await pump(tester, notice: 44);
    expect(controller.offset, 0);
    expect(tester.getTopLeft(find.text('0')).dy, 44);
  });
}
