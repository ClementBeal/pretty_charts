import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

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

  test('a Cartesian cannot be interpolated into a Polar', () {
    const cartesian = Cartesian(
      x: LinearScale(0, 4),
      y: LinearScale(0, 10),
    );

    expect(cartesian.lerpTo(polar, 0.5), isNull);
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

  test('a CartesianAxis needs no room in a Polar', () {
    expect(const CartesianAxis.left().measure(polar), EdgeInsets.zero);
  });

  test('findCoord tells how visible a coord is during a morph', () {
    const cartesian = Cartesian(
      x: LinearScale(0, 4),
      y: LinearScale(0, 10),
    );
    const blended = BlendedCoord(cartesian, polar, 0.25);

    expect(findCoord<Polar>(polar), (coord: polar, opacity: 1));
    expect(findCoord<Polar>(blended), (coord: polar, opacity: 0.25));
    expect(findCoord<Cartesian>(blended), (coord: cartesian, opacity: 0.75));
    expect(findCoord<Polar>(cartesian), isNull);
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
