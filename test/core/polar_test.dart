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

  test('zooms along the radius, the ring under the pointer staying', () {
    // At radius 5 of 10, 25 pixels from the center.
    const focalPoint = Offset(125, 50);

    final zoomed = polar.zoomed(focalPoint, 2, plotArea);

    expect(zoomed.radius, const LinearScale(2.5, 7.5));
    expect(zoomed.project(1, 5, plotArea), offsetMoreOrLessEquals(focalPoint));
    expect(zoomed.angle, polar.angle);
  });

  test('a drag turns the chart and moves the rings, the point following', () {
    // A quarter turn, from the right of the center to below it, and
    // further away from it.
    final from = polar.project(1, 4, plotArea);
    final to = polar.project(2, 6, plotArea);

    final panned = polar.panned(from, to, plotArea);

    expect(panned.project(1, 4, plotArea), offsetMoreOrLessEquals(to));
    expect(panned.startAngle, moreOrLessEquals(polar.startAngle + pi / 2));
  });

  test('turns the shorter way across the left of the circle', () {
    // From just above the left to just below it: a small turn backwards,
    // not almost a whole turn.
    final panned = polar.panned(
      const Offset(50, 49),
      const Offset(50, 51),
      plotArea,
    );

    expect((panned.startAngle - polar.startAngle).abs(), lessThan(0.1));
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

    test('rolls up at a steady pace, inside the plot', () {
      const months = Cartesian(x: LinearScale(0, 12), y: LinearScale(0, 30));
      const year = Polar(angle: LinearScale(0, 12), radius: LinearScale(0, 30));
      const area = Rect.fromLTWH(0, 0, 400, 400);
      const steps = 400;
      Offset at(int step, double x, double y) =>
          CartesianPolarMorph(months, year, step / steps).project(x, y, area);

      for (var step = 1; step < steps; step++) {
        for (final (x, y) in [(0.0, 30.0), (12.0, 30.0), (6.0, 0.0)]) {
          final pixel = at(step, x, y);
          expect(area.inflate(1e-6).contains(pixel), isTrue);
          if (step == 1) continue;
          // From one step to the next, the speed changes by less than a
          // pixel: no jolt as the arc passes the right, bottom or left of
          // the circle. It used to change by 6.
          final speedChange =
              (at(step + 1, x, y) - pixel) - (pixel - at(step - 1, x, y));
          expect(speedChange.distance, lessThan(1),
              reason: 'at ${step / steps}');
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

    test('rolls the x axis up with the marks instead of fading in place', () {
      final morph = CartesianPolarMorph(cartesian, polar, 0.5);
      final canvas = TestRecordingCanvas();

      const axis = CartesianAxis.bottom(tickCount: 4);
      axis
        ..paint(canvas, morph, plotArea)
        // The axis line, over the marks.
        ..paintOver(canvas, morph, plotArea);

      // Each tick starts where the morph puts its value on the x axis. On
      // the shrinking arc, the labels that no longer fit are left out, with
      // their tick.
      final tickStarts = [
        for (final invocation in canvas.invocations)
          if (invocation.invocation.memberName == #drawLine)
            invocation.invocation.positionalArguments[0] as Offset,
      ];
      expect(tickStarts, isNotEmpty);
      final tickPixels = [
        for (var x = 0.0; x <= 4; x++) morph.project(x, 0, plotArea),
      ];
      for (final start in tickStarts) {
        expect(
          tickPixels.any((pixel) => (pixel - start).distance < 1e-6),
          isTrue,
          reason: '$start is not on a tick',
        );
      }
      // Half rolled, the axis line is half a circle: not straight any more.
      final axisLine = _drawnPaths(canvas).single;
      final end = morph.project(4, 0, plotArea);
      final start = morph.project(0, 0, plotArea);
      final length =
          axisLine.computeMetrics().fold(0.0, (sum, m) => sum + m.length);
      expect(length, greaterThan((end - start).distance * 1.2));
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

    test('draws a circle per radius tick and a spoke per angle tick', () {
      final canvas = TestRecordingCanvas();

      const PolarAxis(angleTickCount: 4, radiusTickCount: 2)
          .paint(canvas, polar, plotArea);

      // Radius ticks 0, 5, 10: no circle for 0, at the center. Angle ticks
      // 0, 1, 2, 3, 4: 4 is a full turn, on the spoke of 0.
      final lines = _drawnPaths(canvas);
      expect(lines, hasLength(2 + 4));
      final outerCircle = lines[1].getBounds();
      expect(outerCircle.center.dx, closeTo(100, 0.01));
      expect(outerCircle.width, closeTo(100, 0.5));
    });

    test('unrolls its grid with the chart instead of fading in place', () {
      const cartesian = Cartesian(
        x: LinearScale(0, 4),
        y: LinearScale(0, 10),
      );
      final morph = CartesianPolarMorph(cartesian, polar, 0.5);
      final canvas = TestRecordingCanvas();

      const PolarAxis(angleTickCount: 4, radiusTickCount: 2)
          .paint(canvas, morph, plotArea);

      // The spoke of angle 1 goes from where the morph puts the center to
      // where it puts the edge, as the marks do.
      final spoke = _drawnPaths(canvas)[2 + 1];
      final ends = [
        morph.project(1, 0, plotArea),
        morph.project(1, 10, plotArea),
      ];
      final bounds = spoke.getBounds();
      expect(
          bounds.topLeft,
          offsetMoreOrLessEquals(
            Offset(min(ends[0].dx, ends[1].dx), min(ends[0].dy, ends[1].dy)),
            epsilon: 0.01,
          ));
      expect(
          bounds.bottomRight,
          offsetMoreOrLessEquals(
            Offset(max(ends[0].dx, ends[1].dx), max(ends[0].dy, ends[1].dy)),
            epsilon: 0.01,
          ));
    });
  });
}

List<Path> _drawnPaths(TestRecordingCanvas canvas) => [
      for (final invocation in canvas.invocations)
        if (invocation.invocation.memberName == #drawPath)
          invocation.invocation.positionalArguments[0] as Path,
    ];
