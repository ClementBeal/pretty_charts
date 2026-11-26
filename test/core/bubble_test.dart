import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts_next.dart';
import 'package:pretty_charts/src/core/mark_painting.dart';
import 'package:pretty_charts/src/core/marks_transition.dart';

void main() {
  const red = Color(0xFFFF0000);

  PointsMark bubbles(Object key, List<double> positions, List<double> radii) =>
      PointsMark(
        key: key,
        positions: Float64List.fromList(positions),
        color: red,
        radii: Float64List.fromList(radii),
      );

  group('BubbleLayer', () {
    test('gives each bubble an area proportional to its size', () {
      const layer = BubbleLayer(
        key: 'cities',
        x: [1, 2, 3],
        y: [10, 20, 30],
        size: [100, 25, 0],
        color: red,
        maxRadius: 20,
      );

      final points = layer.build().single as PointsMark;

      expect(points.key, 'cities');
      expect(points.positions, [1, 10, 2, 20, 3, 30]);
      // A quarter of the size: a quarter of the area, half the radius.
      expect(points.radii, [20, 10, 0]);
    });

    test('sizes the bubbles against maxSize when given', () {
      const layer = BubbleLayer(
        key: 'small',
        x: [1],
        y: [1],
        size: [25],
        color: red,
        maxRadius: 20,
        maxSize: 100,
      );

      expect((layer.build().single as PointsMark).radii, [10]);
    });

    test('draws no bubble for a size that is negative or missing', () {
      const layer = BubbleLayer(
        key: 'odd',
        x: [1, 2, 3],
        y: [1, 2, 3],
        size: [4, -4, double.nan],
        color: red,
        maxRadius: 10,
      );

      expect((layer.build().single as PointsMark).radii, [10, 0, 0]);
    });

    test('reads the sizes of items', () {
      final layer = BubbleLayer.from(
        const [(x: 1, y: 2, people: 9), (x: 3, y: 4, people: 1)],
        key: 'items',
        x: (item) => item.x,
        y: (item) => item.y,
        size: (item) => item.people,
        color: red,
        maxRadius: 9,
      );

      final points = layer.build().single as PointsMark;

      expect(points.positions, [1, 2, 3, 4]);
      expect(points.radii, [9, 3]);
      expect(layer.itemAt(1), (x: 3, y: 4, people: 1));
    });
  });

  group('transitions', () {
    test('resize each bubble', () {
      final halfway = lerpMark(
        bubbles('a', [0, 0, 1, 1], [10, 2]),
        bubbles('a', [0, 0, 1, 1], [20, 4]),
        0.5,
      ) as PointsMark;

      expect(halfway.radii, [15, 3]);
    });

    test('turn points of one radius into bubbles', () {
      final halfway = lerpMark(
        PointsMark(
          key: 'a',
          positions: Float64List.fromList([0, 0, 1, 1]),
          color: red,
          radius: 4,
        ),
        bubbles('a', [0, 0, 1, 1], [10, 20]),
        0.5,
      ) as PointsMark;

      expect(halfway.radii, [7, 12]);
    });

    test('shrink each bubble from its own size', () {
      final transition = MarksTransition(
        [
          bubbles('gone', [0, 0, 1, 1], [10, 20])
        ],
        [],
      );

      final start = transition.at(0).single as ShapesMark;

      expect(start.strokeWidths, [20, 40]);
    });
  });

  group('hit test', () {
    const coord = Cartesian(x: LinearScale(0, 100), y: LinearScale(0, 100));
    const plotArea = Rect.fromLTWH(0, 0, 100, 100);

    ChartHit? hitAt(List<Mark> marks, Offset position) =>
        hitTestMarks(marks, position, coord, plotArea, maxDistance: 5);

    test('finds a bubble anywhere inside it', () {
      final big = bubbles('big', [50, 50], [30]);

      // 25 pixels from its center, 5 inside its edge.
      expect(hitAt([big], const Offset(75, 50))?.index, 0);
      // 40 pixels from its center, 10 beyond its edge.
      expect(hitAt([big], const Offset(90, 50)), isNull);
    });

    test('finds the smallest of overlapping bubbles, on top', () {
      final marks = [
        bubbles('cities', [50, 50, 55, 50], [5, 30])
      ];

      expect(hitAt(marks, const Offset(52, 50))?.index, 0);
      expect(hitAt(marks, const Offset(70, 50))?.index, 1);
    });
  });

  testWidgets('paints the largest bubbles first, under the smaller ones',
      (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 100,
            height: 100,
            child: Chart(
              coord: Cartesian(
                x: LinearScale(0, 100),
                y: LinearScale(0, 100),
              ),
              layers: [
                BubbleLayer(
                  key: 'cities',
                  x: [20, 80],
                  y: [50, 50],
                  size: [1, 4],
                  color: red,
                  maxRadius: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(
      find.byType(Chart),
      paints
        ..circle(x: 80, y: 50, radius: 20, color: red)
        ..circle(x: 20, y: 50, radius: 10, color: red),
    );
  });
}
