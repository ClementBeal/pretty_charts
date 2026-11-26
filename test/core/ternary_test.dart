import 'dart:math';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts_next.dart';
import 'package:pretty_charts/src/core/mark_painting.dart';

void main() {
  const ternary = Ternary(total: 100);
  // A 200×100 area: the triangle is 100 high, with sides of 200 / √3, its
  // top corner at (100, 0).
  const plotArea = Rect.fromLTWH(0, 0, 200, 100);
  final halfSide = 100 / sqrt(3);

  test('puts each part at its corner', () {
    // x is the part of the right corner, y of the top one.
    expect(ternary.project(0, 100, plotArea), const Offset(100, 0));
    expect(
      ternary.project(0, 0, plotArea),
      offsetMoreOrLessEquals(Offset(100 - halfSide, 100)),
    );
    expect(
      ternary.project(100, 0, plotArea),
      offsetMoreOrLessEquals(Offset(100 + halfSide, 100)),
    );
  });

  test('puts three equal parts in the middle of the triangle', () {
    expect(
      ternary.project(100 / 3, 100 / 3, plotArea),
      offsetMoreOrLessEquals(const Offset(100, 200 / 3)),
    );
  });

  test('fits the triangle in the shorter side of the plot', () {
    // As wide as high: the width is the side, the triangle is centered.
    const square = Rect.fromLTWH(0, 0, 100, 100);
    final height = 100 * sqrt(3) / 2;

    expect(
      ternary.project(0, 100, square),
      offsetMoreOrLessEquals(Offset(50, 50 - height / 2)),
    );
    expect(
      ternary.project(0, 0, square),
      offsetMoreOrLessEquals(Offset(0, 50 + height / 2)),
    );
  });

  test('ignores the data: the triangle shows every mix', () {
    expect(ternary.fitToData((min: 10, max: 20), (min: 0, max: 5)), ternary);
  });

  test('finds the data point at a pixel', () {
    final pixel = ternary.project(30, 50, plotArea);

    final (right, top) = ternary.unproject(pixel, plotArea);

    expect(right, moreOrLessEquals(30));
    expect(top, moreOrLessEquals(50));
  });

  group('zoomed', () {
    test('shows a smaller triangle, the point under the pointer staying', () {
      final focalPoint = ternary.project(30, 50, plotArea);

      final zoomed = ternary.zoomed(focalPoint, 2, plotArea);

      expect(zoomed.span, moreOrLessEquals(50));
      // Each minimum half way to the share of its part at the pointer.
      expect(zoomed.minRight, moreOrLessEquals(15));
      expect(zoomed.minTop, moreOrLessEquals(25));
      expect(zoomed.minLeft, moreOrLessEquals(10));
      expect(
          zoomed.project(30, 50, plotArea), offsetMoreOrLessEquals(focalPoint));
    });

    test('never shows more than the whole triangle', () {
      final zoomed = ternary.zoomed(const Offset(100, 50), 4, plotArea);

      expect(zoomed.zoomed(const Offset(80, 70), 0.1, plotArea), ternary);
    });
  });

  test('zoomed in, leaves out the data beyond its triangle', () {
    expect(ternary.clip(plotArea), isNull);

    const zoomedIn = Ternary(total: 100, minRight: 20, minTop: 20, minLeft: 20);
    final clip = zoomedIn.clip(plotArea)!;

    expect(clip.contains(zoomedIn.project(30, 40, plotArea)), isTrue);
    // No silt: outside of the triangle that starts at 20 % of it.
    expect(clip.contains(zoomedIn.project(0, 50, plotArea)), isFalse);
  });

  group('panned', () {
    const zoomedIn = Ternary(total: 100, minRight: 20, minTop: 20, minLeft: 20);

    test('moves the content with the drag', () {
      final from = zoomedIn.project(40, 30, plotArea);
      const drag = Offset(5, -3);

      final panned = zoomedIn.panned(from, from + drag, plotArea);

      expect(
        panned.project(40, 30, plotArea),
        offsetMoreOrLessEquals(from + drag),
      );
      expect(panned.span, moreOrLessEquals(zoomedIn.span));
    });

    test('stops at the sides of the whole triangle', () {
      // Far down: the content goes down, the view up, as far as the top
      // corner.
      final panned = zoomedIn.panned(
        const Offset(100, 50),
        const Offset(100, 500),
        plotArea,
      );

      for (final minimum in [panned.minRight, panned.minTop, panned.minLeft]) {
        expect(minimum, greaterThanOrEqualTo(0));
      }
      expect(panned.span, moreOrLessEquals(zoomedIn.span));
    });

    test('the whole triangle stays as it is', () {
      expect(
        ternary.panned(const Offset(100, 50), const Offset(130, 20), plotArea),
        ternary,
      );
    });
  });

  test('blends into another kind of coord', () {
    const cartesian = Cartesian(
      x: LinearScale(0, 100),
      y: LinearScale(0, 100),
    );
    expect(ternary.lerpTo(cartesian, 0.5), isNull);
    expect(cartesian.lerpTo(ternary, 0.5), isNull);
    expect(
      ternary.lerpTo(const Ternary(), 0.5),
      const Ternary(total: 50.5),
    );
  });

  group('TernaryAxis', () {
    const axis = TernaryAxis(top: 'Clay', left: 'Sand', right: 'Silt');

    test('needs room around the triangle for its labels and titles', () {
      final margins = axis.measure(ternary);

      expect(margins.left, greaterThan(0));
      expect(margins.right, greaterThan(0));
      expect(margins.bottom, greaterThan(0));
      expect(
        margins.top,
        greaterThan(const TernaryAxis().measure(ternary).top),
      );
    });

    test('needs no room in another coord', () {
      expect(
        axis.measure(
          const Cartesian(x: LinearScale(0, 1), y: LinearScale(0, 1)),
        ),
        EdgeInsets.zero,
      );
    });

    test('needs room halfway through a blend from a Cartesian', () {
      const blend = BlendedCoord(
        Cartesian(x: LinearScale(0, 1), y: LinearScale(0, 1)),
        ternary,
        0.5,
      );

      expect(axis.measure(blend), axis.measure(ternary));
    });
  });

  group('PolygonLayer', () {
    const red = Color(0xFFFF0000);
    const blue = Color(0xFF0000FF);
    // The bottom third of the triangle: less than a third of clay.
    const clayPoor = PolygonLayer(
      key: 'clay poor',
      x: [100, 0, 0, 200 / 3],
      y: [0, 0, 100 / 3, 100 / 3],
      color: red,
    );

    test('builds one closed shape through its points', () {
      final [mark as ShapesMark] = clayPoor.build();

      expect(mark.shapes.single, [100, 0, 0, 0, 0, 100 / 3, 200 / 3, 100 / 3]);
      expect(mark.strokeWidths, [0]);
    });

    test('is hit inside, at its middle', () {
      // Between the bottom corners, a little above the bottom side.
      final hit = hitTestMarks(
        clayPoor.build(),
        const Offset(100, 95),
        ternary,
        plotArea,
        maxDistance: 24,
      );

      expect(hit?.layerKey, 'clay poor');
      expect(hit?.index, 0);
      // The middle of its area: 42.2 % of silt, 15.6 % of clay.
      expect(hit!.x, moreOrLessEquals(380 / 9));
      expect(hit.y, moreOrLessEquals(140 / 9));

      expect(
        hitTestMarks(
          clayPoor.build(),
          const Offset(100, 10),
          ternary,
          plotArea,
          maxDistance: 24,
        ),
        isNull,
      );
    });

    test('lets a point on it be hit first', () {
      final marks = [
        ...clayPoor.build(),
        ...const ScatterLayer(key: 'soil', x: [45], y: [10], color: blue)
            .build(),
      ];
      final point = ternary.project(45, 10, plotArea);

      final hit = hitTestMarks(
        marks,
        point + const Offset(3, 0),
        ternary,
        plotArea,
        maxDistance: 24,
      );

      expect(hit?.layerKey, 'soil');
    });

    testWidgets('shows its key in a tooltip, and morphs from a Cartesian',
        (tester) async {
      Widget chart(Coord coord) => Directionality(
            textDirection: TextDirection.ltr,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: 400,
                height: 300,
                child: Chart(
                  coord: coord,
                  axes: const [
                    CartesianAxis.bottom(),
                    CartesianAxis.left(),
                    TernaryAxis(top: 'Clay', left: 'Sand', right: 'Silt'),
                  ],
                  layers: const [clayPoor],
                  tooltipBuilder: (context, hit) => Text('${hit.layerKey}'),
                ),
              ),
            ),
          );

      await tester.pumpWidget(
        chart(const Cartesian(x: LinearScale(0, 100), y: LinearScale(0, 100))),
      );
      await tester.pumpWidget(chart(ternary));
      // Halfway through the morph, axes of both coords fading.
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();

      final renderChart =
          tester.allRenderObjects.whereType<RenderChart>().single;
      final pixel = ternary.project(30, 10, renderChart.plotArea);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      await mouse.moveTo(pixel);
      await tester.pump();
      expect(find.text('clay poor'), findsOneWidget);
      await mouse.removePointer();
    });
  });
}
