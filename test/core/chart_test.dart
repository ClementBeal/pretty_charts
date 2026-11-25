import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/src/core/cartesian.dart';
import 'package:pretty_charts/src/core/cartesian_axis.dart';
import 'package:pretty_charts/src/core/chart.dart';
import 'package:pretty_charts/src/core/line_layer.dart';
import 'package:pretty_charts/src/core/linear_scale.dart';
import 'package:pretty_charts/src/core/scatter_layer.dart';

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
}
