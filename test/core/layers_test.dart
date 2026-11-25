import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/src/core/core.dart';
import 'package:pretty_charts/src/core/line_layer.dart';
import 'package:pretty_charts/src/core/scatter_layer.dart';

void main() {
  const red = Color(0xFFFF0000);

  test('LineLayer builds one path through the points, in order', () {
    const layer = LineLayer(
      key: 'france',
      x: [1990, 1991, 1992],
      y: [76.8, 77.0, 77.3],
      color: red,
      strokeWidth: 3,
    );

    final marks = layer.build();

    expect(marks, hasLength(1));
    final path = marks.single as PathMark;
    expect(path.key, 'france');
    expect(path.points, [1990, 76.8, 1991, 77.0, 1992, 77.3]);
    expect(path.color, red);
    expect(path.strokeWidth, 3);
  });

  test('ScatterLayer builds one mark holding every point', () {
    const layer = ScatterLayer(
      key: 'samples',
      x: [1, 2],
      y: [10, 20],
      color: red,
      radius: 6,
    );

    final marks = layer.build();

    expect(marks, hasLength(1));
    final points = marks.single as PointsMark;
    expect(points.key, 'samples');
    expect(points.positions, [1, 10, 2, 20]);
    expect(points.color, red);
    expect(points.radius, 6);
  });
}
