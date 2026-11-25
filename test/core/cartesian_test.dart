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
}
