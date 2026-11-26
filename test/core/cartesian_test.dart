import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/src/core/cartesian.dart';
import 'package:pretty_charts/src/core/linear_scale.dart';

void main() {
  const coord = Cartesian(
    x: LinearScale(1990, 2000),
    y: LinearScale(60, 90),
  );
  const plotArea = Rect.fromLTWH(50, 20, 100, 300);

  test('puts the domain minimum at the bottom left of the plot area', () {
    expect(coord.project(1990, 60, plotArea), const Offset(50, 320));
  });

  test('puts the domain maximum at the top right of the plot area', () {
    expect(coord.project(2000, 90, plotArea), const Offset(150, 20));
  });

  test('puts the middle of the domain at the center of the plot area', () {
    expect(coord.project(1995, 75, plotArea), plotArea.center);
  });

  test('zoomed keeps the data point under the focal point in place', () {
    const focalPoint = Offset(75, 245);
    const dataPointUnderFocal = (1992.5, 67.5);
    expect(
      coord.project(dataPointUnderFocal.$1, dataPointUnderFocal.$2, plotArea),
      focalPoint,
    );

    final zoomed = coord.zoomed(focalPoint, 3, plotArea);

    expect(
      zoomed.project(dataPointUnderFocal.$1, dataPointUnderFocal.$2, plotArea),
      offsetMoreOrLessEquals(focalPoint),
    );
  });

  test('panned moves every data point by the drag', () {
    const drag = Offset(10, -30);
    const from = Offset(100, 100);
    final panned = coord.panned(from, from + drag, plotArea);

    expect(
      panned.project(1995, 75, plotArea),
      offsetMoreOrLessEquals(coord.project(1995, 75, plotArea) + drag),
    );
  });

  test('lerpTo interpolates the scales', () {
    const other = Cartesian(
      x: LinearScale(2000, 2010),
      y: LinearScale(60, 90),
    );

    expect(
      coord.lerpTo(other, 0.5),
      const Cartesian(x: LinearScale(1995, 2005), y: LinearScale(60, 90)),
    );
  });
}
