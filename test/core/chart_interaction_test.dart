import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

void main() {
  const red = Color(0xFFFF0000);

  /// A 100×100 chart showing 0..[max] on both axes, with a point at (5, 5)
  /// and another one at (10, 10).
  Widget chart({
    double max = 10,
    ChartController? controller,
    bool interactive = true,
  }) =>
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 100,
            height: 100,
            child: Chart(
              coord: Cartesian(x: LinearScale(0, max), y: LinearScale(0, max)),
              controller: controller,
              interactive: interactive,
              transition: const ChartTransition(
                duration: Duration(milliseconds: 400),
                curve: Curves.linear,
              ),
              layers: const [
                ScatterLayer(
                  key: 'points',
                  x: [5, 10],
                  y: [5, 10],
                  color: red,
                ),
              ],
            ),
          ),
        ),
      );

  /// Where the chart painted its points, in its own coordinates:
  /// `x0, y0, x1, y1`.
  List<double> paintedPoints(WidgetTester tester) {
    late Float32List painted;
    expect(
      find.byType(Chart),
      paints
        ..something((method, arguments) {
          if (method != #drawRawPoints) return false;
          painted = arguments[1] as Float32List;
          return true;
        }),
    );
    return painted;
  }

  testWidgets('dragging moves the points with the finger', (tester) async {
    await tester.pumpWidget(chart());
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(Chart)),
    );
    // Past the distance a finger must move before it counts as a drag.
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();
    final before = paintedPoints(tester);

    await gesture.moveBy(const Offset(20, -10));
    await tester.pump();
    final after = paintedPoints(tester);
    await gesture.up();
    // Let the double-tap detector give up waiting for a second tap.
    await tester.pump(kDoubleTapTimeout);

    expect(after[0] - before[0], closeTo(20, 0.01));
    expect(after[1] - before[1], closeTo(-10, 0.01));
  });

  testWidgets('follows the finger when the app rebuilds it on each move', (
    tester,
  ) async {
    final controller = ChartController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      ListenableBuilder(
        listenable: controller,
        builder: (context, _) => chart(controller: controller),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.byType(Chart)),
    );
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();
    final before = paintedPoints(tester);

    await gesture.moveBy(const Offset(20, 0));
    await tester.pump();
    expect(paintedPoints(tester)[0] - before[0], closeTo(20, 1e-3));
    await gesture.up();
    // Let the double-tap detector give up waiting for a second tap.
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
  });

  testWidgets('scrolling zooms around the mouse', (tester) async {
    await tester.pumpWidget(chart());
    // The point (5, 5) is at the center of the chart.
    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(
      mouse.hover(tester.getCenter(find.byType(Chart))),
    );

    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -200)));
    await tester.pump();
    final points = paintedPoints(tester);

    // The point under the mouse stays, the other one moves away from it.
    expect(points[0], closeTo(50, 0.01));
    expect(points[1], closeTo(50, 0.01));
    expect(points[2], greaterThan(100));
    expect(points[3], lessThan(0));
  });

  testWidgets('double-tapping goes back to the chart coord, animated',
      (tester) async {
    final controller = ChartController();
    await tester.pumpWidget(chart(controller: controller));
    controller.jumpTo(
      const Cartesian(x: LinearScale(0, 20), y: LinearScale(0, 20)),
    );
    await tester.pump();
    expect(paintedPoints(tester).sublist(2), [50, 50]);

    await tester.tap(find.byType(Chart));
    await tester.pump(kDoubleTapMinTime);
    await tester.tap(find.byType(Chart));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    // Halfway, the axes go up to 15: (10, 10) is at two thirds.
    expect(paintedPoints(tester)[2], closeTo(100 * 10 / 15, 0.01));

    await tester.pumpAndSettle();
    expect(controller.view, isNull);
    expect(paintedPoints(tester).sublist(2), [100, 0]);
  });

  testWidgets('a new chart coord is animated, even after a gesture',
      (tester) async {
    final controller = ChartController();
    await tester.pumpWidget(chart(controller: controller));
    controller.jumpTo(
      const Cartesian(x: LinearScale(0, 20), y: LinearScale(0, 20)),
    );
    await tester.pump();
    controller.jumpTo(null);
    await tester.pump();
    expect(paintedPoints(tester).sublist(2), [100, 0]);

    await tester.pumpWidget(chart(controller: controller, max: 20));
    await tester.pump(const Duration(milliseconds: 200));
    expect(paintedPoints(tester)[2], closeTo(100 * 10 / 15, 0.01));
  });

  testWidgets('ignores gestures when not interactive', (tester) async {
    await tester.pumpWidget(chart(interactive: false));
    final before = paintedPoints(tester);

    await tester.drag(find.byType(Chart), const Offset(40, 40));
    await tester.pump();

    expect(paintedPoints(tester), before);
  });

  testWidgets(
      'not zoomable, leaves the wheel and the trackpad to the page, and still '
      'pans', (tester) async {
    final controller = ChartController();
    final scroll = ScrollController();
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: ListView(
          controller: scroll,
          children: [
            SizedBox(
              height: 100,
              child: Chart(
                coord: const Cartesian(
                  x: LinearScale(0, 10),
                  y: LinearScale(0, 10),
                ),
                layers: const [],
                controller: controller,
                interactive: true,
                zoomable: false,
              ),
            ),
            const SizedBox(height: 2000),
          ],
        ),
      ),
    );
    final center = tester.getCenter(find.byType(Chart));

    final mouse = TestPointer(1, PointerDeviceKind.mouse);
    await tester.sendEventToBinding(mouse.hover(center));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 20)));
    await tester.pump();
    expect(scroll.offset, 20);

    final trackpad = await tester.createGesture(
      kind: PointerDeviceKind.trackpad,
    );
    await trackpad.panZoomStart(center);
    await trackpad.panZoomUpdate(center, pan: const Offset(0, -30));
    await trackpad.panZoomUpdate(center, pan: const Offset(0, -40));
    await trackpad.panZoomEnd();
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(20));
    await trackpad.panZoomStart(center);
    await trackpad.panZoomUpdate(center, pan: const Offset(60, 0));
    await trackpad.panZoomUpdate(center, pan: const Offset(90, 0));
    await trackpad.panZoomEnd();
    await tester.pumpAndSettle();
    expect(controller.view, isNull);

    scroll.jumpTo(0);
    await tester.pump();
    await tester.drag(
      find.byType(Chart),
      const Offset(40, 0),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump(kDoubleTapTimeout);
    expect(controller.view, isNotNull);
  });
}
