import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

void main() {
  const blue = Color(0xFF0000FF);
  const red = Color(0xFFFF0000);

  Widget chartOf200x100({List<CartesianAxis> axes = const []}) =>
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 200,
            height: 100,
            child: Chart(
              axes: axes,
              coord: const Cartesian(
                x: LinearScale(0, 10),
                y: LinearScale(0, 10),
              ),
              layers: const [
                LineLayer(
                  key: 'line',
                  x: [0, 10],
                  y: [0, 10],
                  color: blue,
                  strokeWidth: 3,
                ),
                ScatterLayer(
                  key: 'points',
                  x: [0, 5, 10],
                  y: [0, 5, 10],
                  color: red,
                  radius: 4,
                ),
              ],
            ),
          ),
        ),
      );

  testWidgets('paints the line, then the points on top', (tester) async {
    await tester.pumpWidget(chartOf200x100());

    expect(
      find.byType(Chart),
      paints
        ..path(color: blue, strokeWidth: 3, style: PaintingStyle.stroke)
        ..something((method, arguments) => method == #drawRawPoints),
    );
  });

  testWidgets('projects the points into the chart area, y upwards',
      (tester) async {
    await tester.pumpWidget(chartOf200x100());

    // In the chart's own 200×100 coordinates: (0, 0) is the bottom left
    // corner, (10, 10) the top right one.
    expect(
      find.byType(Chart),
      paints
        ..something((method, arguments) {
          if (method != #drawRawPoints) return false;
          expect(
            arguments[1] as Float32List,
            [0, 100, 100, 50, 200, 0],
          );
          expect((arguments[2] as Paint).color, red);
          expect((arguments[2] as Paint).strokeWidth, 8);
          return true;
        }),
    );
  });

  testWidgets('fills each bar', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 200,
            height: 100,
            child: Chart(
              coord: Cartesian(x: LinearScale(0, 10), y: LinearScale(0, 10)),
              layers: [
                BarLayer(key: 'bars', x: [5], y: [5], width: 2, color: red),
              ],
            ),
          ),
        ),
      ),
    );

    // From x 4 to 6 and y 0 to 5: 80..120 and 100..50 in pixels.
    expect(
      find.byType(Chart),
      paints
        ..path(
          color: red,
          includes: [const Offset(100, 75)],
          excludes: [const Offset(60, 75), const Offset(100, 40)],
        ),
    );
  });

  testWidgets('leaves room for the axes around the plot', (tester) async {
    await tester.pumpWidget(
      chartOf200x100(
        axes: const [CartesianAxis.bottom(), CartesianAxis.left()],
      ),
    );

    expect(
      find.byType(Chart),
      paints
        ..something((method, arguments) {
          if (method != #drawRawPoints) return false;
          final points = arguments[1] as Float32List;
          final (firstX, firstY) = (points[0], points[1]);
          final (lastX, lastY) = (points[4], points[5]);
          // (0, 0) moved right and up to make room for the left and bottom
          // axes; (10, 10) moved left and down for the overflowing labels.
          expect(firstX, greaterThan(0));
          expect(firstY, lessThan(100));
          expect(lastX, lessThan(200));
          expect(lastY, greaterThan(0));
          return true;
        }),
    );
  });

  group('transition', () {
    Widget scatterAt(double y) => Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox(
              width: 100,
              height: 100,
              child: Chart(
                coord: const Cartesian(
                  x: LinearScale(0, 10),
                  y: LinearScale(0, 10),
                ),
                transition: const ChartTransition(
                  duration: Duration(milliseconds: 400),
                  curve: Curves.linear,
                ),
                layers: [
                  ScatterLayer(key: 'point', x: const [5], y: [y], color: red),
                ],
              ),
            ),
          ),
        );

    /// Screen y of the single point the chart paints.
    PaintPattern paintsPointAtScreenY(double screenY) => paints
      ..something((method, arguments) {
        if (method != #drawRawPoints) return false;
        expect((arguments[1] as Float32List)[1], closeTo(screenY, 0.01));
        return true;
      });

    testWidgets('moves the marks progressively to their new place',
        (tester) async {
      // y = 0 is the bottom of the chart (screen y 100), y = 10 the top
      // (screen y 0).
      await tester.pumpWidget(scatterAt(0));
      expect(find.byType(Chart), paintsPointAtScreenY(100));

      await tester.pumpWidget(scatterAt(10));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(Chart), paintsPointAtScreenY(75));

      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(Chart), paintsPointAtScreenY(50));

      await tester.pumpAndSettle();
      expect(find.byType(Chart), paintsPointAtScreenY(0));
    });

    testWidgets('goes on when built again with the same data', (tester) async {
      await tester.pumpWidget(scatterAt(0));
      await tester.pumpWidget(scatterAt(10));
      await tester.pump(const Duration(milliseconds: 200));

      await tester.pumpWidget(scatterAt(10));
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byType(Chart), paintsPointAtScreenY(25));
    });

    testWidgets('animates a change of axis range', (tester) async {
      Widget pointAtYTenWithYUpTo(double yMax) => Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 100,
                height: 100,
                child: Chart(
                  coord: Cartesian(
                    x: const LinearScale(0, 10),
                    y: LinearScale(0, yMax),
                  ),
                  transition: const ChartTransition(
                    duration: Duration(milliseconds: 400),
                    curve: Curves.linear,
                  ),
                  layers: const [
                    ScatterLayer(key: 'point', x: [5], y: [10], color: red),
                  ],
                ),
              ),
            ),
          );

      // y = 10 is at the top with y up to 10.
      await tester.pumpWidget(pointAtYTenWithYUpTo(10));
      expect(find.byType(Chart), paintsPointAtScreenY(0));

      // Halfway, the y axis goes up to 15: y = 10 is at two thirds.
      await tester.pumpWidget(pointAtYTenWithYUpTo(20));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(Chart), paintsPointAtScreenY(100 - 100 * 10 / 15));

      // With y up to 20, y = 10 is in the middle.
      await tester.pumpAndSettle();
      expect(find.byType(Chart), paintsPointAtScreenY(50));
    });

    testWidgets('fits automatic scales to the data, and follows new data',
        (tester) async {
      Widget pointAt(double y) => Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 100,
                height: 100,
                child: Chart(
                  coord: Cartesian(
                    x: const LinearScale(0, 10),
                    y: LinearScale.auto(),
                  ),
                  transition: const ChartTransition(
                    duration: Duration(milliseconds: 400),
                    curve: Curves.linear,
                  ),
                  layers: [
                    ScatterLayer(
                      key: 'points',
                      x: const [2, 8],
                      y: [-1, y],
                      color: red,
                    ),
                  ],
                ),
              ),
            ),
          );

      // Data from -1 to 1: the y axis goes from -1.5 to 1.5.
      await tester.pumpWidget(pointAt(1));
      expect(
        find.byType(Chart),
        paintsPointAtScreenY(100 - 100 * (-1 + 1.5) / 3),
      );

      // Data from -1 to 3: the y axis goes from -2 to 4, animated.
      await tester.pumpWidget(pointAt(3));
      await tester.pump(const Duration(milliseconds: 200));
      // Halfway, the axis goes from -1.75 to 2.75.
      expect(
        find.byType(Chart),
        paintsPointAtScreenY(100 - 100 * (-1 + 1.75) / 4.5),
      );
      await tester.pumpAndSettle();
      expect(
        find.byType(Chart),
        paintsPointAtScreenY(100 - 100 * (-1 + 2) / 6),
      );
    });

    testWidgets('morphs from a Cartesian to a Polar', (tester) async {
      const cartesian = Cartesian(
        x: LinearScale(0, 4),
        y: LinearScale(0, 10),
      );
      const polar = Polar(angle: LinearScale(0, 4), radius: LinearScale(0, 10));
      Widget pointIn(Coord coord) => Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 100,
                height: 100,
                child: Chart(
                  coord: coord,
                  transition: const ChartTransition(
                    duration: Duration(milliseconds: 400),
                    curve: Curves.linear,
                  ),
                  layers: const [
                    ScatterLayer(key: 'point', x: [1], y: [10], color: red),
                  ],
                ),
              ),
            ),
          );

      // (1, 10) is at the top in Cartesian (screen y 0), at the right edge
      // of the circle in Polar (screen y 50).
      await tester.pumpWidget(pointIn(cartesian));
      expect(find.byType(Chart), paintsPointAtScreenY(0));

      // Halfway, the Cartesian is half rolled up.
      await tester.pumpWidget(pointIn(polar));
      await tester.pump(const Duration(milliseconds: 200));
      final halfRolled = CartesianPolarMorph(cartesian, polar, 0.5)
          .project(1, 10, const Rect.fromLTWH(0, 0, 100, 100));
      expect(find.byType(Chart), paintsPointAtScreenY(halfRolled.dy));

      await tester.pumpAndSettle();
      expect(find.byType(Chart), paintsPointAtScreenY(50));
    });

    testWidgets('starts an interrupting transition from where the marks are',
        (tester) async {
      await tester.pumpWidget(scatterAt(0));
      await tester.pumpWidget(scatterAt(10));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(Chart), paintsPointAtScreenY(50));

      // Going back to y = 0 from the middle, not from the top.
      await tester.pumpWidget(scatterAt(0));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.byType(Chart), paintsPointAtScreenY(75));
    });
  });

  testWidgets(
      'switching scale and data at once morphs from the scale on screen, '
      'not from nothing', (tester) async {
    Widget chart(Scale y) => Directionality(
          textDirection: TextDirection.ltr,
          child: Chart(
            coord: Cartesian(x: const LinearScale(0, 10), y: y),
            // New layer objects, like a screen building them in build().
            // ignore: prefer_const_literals_to_create_immutables
            layers: [
              // ignore: prefer_const_constructors
              LineLayer(
                key: 'line',
                x: const [0, 10],
                y: const [1, 1000],
                color: blue,
              ),
            ],
          ),
        );

    await tester.pumpWidget(chart(const LogScale(1, 1000)));
    await tester.pumpWidget(chart(const LinearScale(0, 1000)));
    await tester.pump(const Duration(milliseconds: 100));

    final render = tester.renderObject<RenderChart>(
      find.byType(Chart).first,
    );
    // Both scales are on screen, the log one still the most visible: the
    // axes keep showing it as it morphs.
    final shown = findCoords<Cartesian>(render.coordOnScreen);
    expect(
      shown.map((shown) => shown.coord.y),
      [const LogScale(1, 1000), const LinearScale(0, 1000)],
    );
    expect(shown.first.opacity, greaterThan(0.5));
  });

  testWidgets(
      'switching scale after panning morphs the panned view, '
      'instead of keeping the old scale', (tester) async {
    final controller = ChartController();
    addTearDown(controller.dispose);
    Widget chart(Scale y) => Directionality(
          textDirection: TextDirection.ltr,
          child: Chart(
            controller: controller,
            interactive: true,
            coord: Cartesian(x: const LinearScale(0, 10), y: y),
            layers: const [
              LineLayer(
                key: 'line',
                x: [0, 10],
                y: [1, 1000],
                color: blue,
              ),
            ],
          ),
        );

    await tester.pumpWidget(chart(const LogScale(1, 1000)));
    await tester.drag(find.byType(Chart).first, const Offset(-200, 0));
    await tester.pumpAndSettle();
    final panned = controller.view! as Cartesian;
    expect(panned.x, isNot(const LinearScale(0, 10)));

    await tester.pumpWidget(chart(const LinearScale(0, 1000)));
    await tester.pump(const Duration(milliseconds: 100));
    final render = tester.allRenderObjects.whereType<RenderChart>().single;
    // Morphing to the new scale.
    expect(
      findCoords<Cartesian>(render.coordOnScreen).map((shown) => shown.coord.y),
      [isA<LogScale>(), const LinearScale(0, 1000)],
    );

    await tester.pumpAndSettle();
    // The same stretch of x, the new scale on y.
    final view = controller.view! as Cartesian;
    expect(view.x, panned.x);
    expect(view.y, const LinearScale(0, 1000));
  });
}
