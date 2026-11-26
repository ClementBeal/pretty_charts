import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts_next.dart';
import 'package:pretty_charts/src/core/mark_painting.dart';

void main() {
  const polar = Polar(angle: LinearScale(0, 4), radius: LinearScale(0, 10));
  // A 200×100 area: the circle is centered at (100, 50), with a radius of 50.
  const plotArea = Rect.fromLTWH(0, 0, 200, 100);

  test('puts the start of the angle at the top, turning clockwise', () {
    expect(
      polar.project(0, 10, plotArea),
      offsetMoreOrLessEquals(const Offset(100, 0)),
    );
    expect(
      polar.project(1, 10, plotArea),
      offsetMoreOrLessEquals(const Offset(150, 50)),
    );
    expect(
      polar.project(2, 10, plotArea),
      offsetMoreOrLessEquals(const Offset(100, 100)),
    );
  });

  test('goes from the center to the edge along the radius', () {
    expect(polar.project(1, 0, plotArea), const Offset(100, 50));
    expect(
      polar.project(1, 5, plotArea),
      offsetMoreOrLessEquals(const Offset(125, 50)),
    );
  });

  test('fits its automatic scales to the data', () {
    final fitted = Polar(
      angle: const LinearScale(0, 4),
      radius: LinearScale.auto(),
    ).fitToData((min: 0, max: 4), (min: -1, max: 1));

    expect(
      fitted,
      const Polar(angle: LinearScale(0, 4), radius: LinearScale(-1.5, 1.5)),
    );
  });

  group('CartesianPolarMorph', () {
    const cartesian = Cartesian(
      x: LinearScale(0, 4),
      y: LinearScale(0, 10),
    );
    const dataPoints = [(0.0, 0.0), (1.0, 10.0), (2.5, 5.0), (4.0, 3.0)];

    test('is what a Cartesian and a Polar interpolate into', () {
      expect(
        cartesian.lerpTo(polar, 0.25),
        isA<CartesianPolarMorph>().having((m) => m.progress, 'progress', 0.25),
      );
      // Going back from a Polar: 25% of the way is still 75% rolled up.
      expect(
        polar.lerpTo(cartesian, 0.25),
        isA<CartesianPolarMorph>().having((m) => m.progress, 'progress', 0.75),
      );
    });

    test('starts exactly as the Cartesian and ends exactly as the Polar', () {
      for (final (first, second) in dataPoints) {
        expect(
          CartesianPolarMorph(cartesian, polar, 0)
              .project(first, second, plotArea),
          cartesian.project(first, second, plotArea),
        );
        expect(
          CartesianPolarMorph(cartesian, polar, 1)
              .project(first, second, plotArea),
          polar.project(first, second, plotArea),
        );
      }
    });

    test('does not jump when it starts or ends', () {
      // 1e-6 of a turn: the x axis is an arc of a huge circle, nearly
      // straight.
      for (final (first, second) in dataPoints) {
        expect(
          CartesianPolarMorph(cartesian, polar, 1e-6)
              .project(first, second, plotArea),
          offsetMoreOrLessEquals(
            cartesian.project(first, second, plotArea),
            epsilon: 0.01,
          ),
        );
        expect(
          CartesianPolarMorph(cartesian, polar, 1 - 1e-6)
              .project(first, second, plotArea),
          offsetMoreOrLessEquals(
            polar.project(first, second, plotArea),
            epsilon: 0.01,
          ),
        );
      }
    });

    test('halfway, bends the x axis into an arc that fits the plot area', () {
      final morph = CartesianPolarMorph(cartesian, polar, 0.5);
      final start = morph.project(0, 0, plotArea);
      final middle = morph.project(2, 0, plotArea);
      final end = morph.project(4, 0, plotArea);

      // Not on the straight line between the ends: bent.
      final straightMiddle = Offset.lerp(start, end, 0.5)!;
      expect((middle - straightMiddle).distance, greaterThan(10));

      for (var x = 0.0; x <= 4; x += 0.25) {
        for (final y in [0.0, 10.0]) {
          final pixel = morph.project(x, y, plotArea);
          expect(plotArea.inflate(0.01).contains(pixel), isTrue,
              reason: '($x, $y) is at $pixel');
        }
      }
    });

    test('an interrupted morph rolls back from where it is', () {
      final halfRolled = CartesianPolarMorph(cartesian, polar, 0.5);

      expect(
        halfRolled.lerpTo(cartesian, 0.5),
        isA<CartesianPolarMorph>().having((m) => m.progress, 'progress', 0.25),
      );
    });

    test('fades the Cartesian axes out and the Polar axes in', () {
      final morph = CartesianPolarMorph(cartesian, polar, 0.25);

      expect(findCoords<Cartesian>(morph).single.opacity, 0.75);
      expect(findCoords<Polar>(morph).single.opacity, 0.25);
    });
  });

  test('a BlendedCoord draws each point between its two projections', () {
    const cartesian = Cartesian(
      x: LinearScale(0, 4),
      y: LinearScale(0, 10),
    );
    const blended = BlendedCoord(cartesian, polar, 0.25);

    expect(
      blended.project(1, 10, plotArea),
      Offset.lerp(
        cartesian.project(1, 10, plotArea),
        polar.project(1, 10, plotArea),
        0.25,
      ),
    );
  });

  test('draws a segment as an arc, close enough not to see the pieces', () {
    // From the top to the bottom of the circle, at the full radius: half of
    // the circumference, πR, not the diameter, 2R.
    final line = PathMark(
      key: 'line',
      points: Float64List.fromList([0, 10, 2, 10]),
      color: const Color(0xFF000000),
    );
    final canvas = TestRecordingCanvas();

    paintMark(canvas, line, polar, plotArea);

    final path = canvas.invocations
        .singleWhere(
            (invocation) => invocation.invocation.memberName == #drawPath)
        .invocation
        .positionalArguments[0] as Path;
    final length = path.computeMetrics().fold(0.0, (sum, m) => sum + m.length);
    const radius = 50;
    expect(length, closeTo(pi * radius, 0.5));
  });

  test('a CartesianAxis needs no room in a Polar', () {
    expect(const CartesianAxis.left().measure(polar), EdgeInsets.zero);
  });

  test('findCoords tells how visible a coord is during a morph', () {
    const cartesian = Cartesian(
      x: LinearScale(0, 4),
      y: LinearScale(0, 10),
    );
    const blended = BlendedCoord(cartesian, polar, 0.25);

    expect(findCoords<Polar>(polar), [(coord: polar, opacity: 1)]);
    expect(findCoords<Polar>(blended), [(coord: polar, opacity: 0.25)]);
    expect(
      findCoords<Cartesian>(blended),
      [(coord: cartesian, opacity: 0.75)],
    );
    expect(findCoords<Polar>(cartesian), isEmpty);

    // Between two Cartesians, the old one fades out as the new one fades in.
    const reversed = Cartesian(x: LinearScale(4, 0), y: LinearScale(0, 10));
    expect(
      findCoords<Cartesian>(const BlendedCoord(cartesian, reversed, 0.25)),
      [(coord: cartesian, opacity: 0.75), (coord: reversed, opacity: 0.25)],
    );
  });

  group('PolarAxis', () {
    test('needs room for the angle labels in a Polar, none elsewhere', () {
      final margins = const PolarAxis().measure(polar);

      expect(margins.top, greaterThan(0));
      expect(margins.left, greaterThan(0));
      expect(
        const PolarAxis().measure(
          const Cartesian(x: LinearScale(0, 4), y: LinearScale(0, 10)),
        ),
        EdgeInsets.zero,
      );
    });

    testWidgets('draws a circle per radius tick and a spoke per angle tick',
        (tester) async {
      await tester.pumpWidget(
        const Directionality(
          textDirection: TextDirection.ltr,
          child: Chart(
            coord: polar,
            axes: [PolarAxis(angleTickCount: 4, radiusTickCount: 2)],
            layers: [],
          ),
        ),
      );

      // Radius ticks 0, 5, 10: no circle for 0, at the center.
      expect(find.byType(Chart), paintsExactlyCountTimes(#drawCircle, 2));
      // Angle ticks 0, 1, 2, 3, 4: 4 is a full turn, on the spoke of 0.
      expect(find.byType(Chart), paintsExactlyCountTimes(#drawLine, 4));
    });
  });
}
