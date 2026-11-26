import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/src/core/blended_coord.dart';
import 'package:pretty_charts/src/core/cartesian.dart';
import 'package:pretty_charts/src/core/cartesian_axis.dart';
import 'package:pretty_charts/src/core/linear_scale.dart';
import 'package:pretty_charts/src/core/log_scale.dart';

void main() {
  const coord = Cartesian(x: LinearScale(0, 10), y: LinearScale(0, 10));

  test('the bottom axis needs room below the plot, not above', () {
    final margins = const CartesianAxis.bottom().measure(coord);

    expect(margins.bottom, greaterThan(0));
    expect(margins.top, 0);
  });

  test('the left axis needs room left of the plot, not right', () {
    final margins = const CartesianAxis.left().measure(coord);

    expect(margins.left, greaterThan(0));
    expect(margins.right, 0);
  });

  test('a title takes more room, across the axis', () {
    const withoutTitle = CartesianAxis.left();
    const withTitle = CartesianAxis.left(title: 'Speed (m/s)');

    expect(
      withTitle.measure(coord).left,
      greaterThan(withoutTitle.measure(coord).left),
    );
  });

  test('stays one axis between linear and log, its ticks moving with the data',
      () {
    const linear = Cartesian(x: LinearScale(0, 10), y: LinearScale(0, 1000));
    const log = Cartesian(x: LinearScale(0, 10), y: LogScale(1, 1000));
    const switching = BlendedCoord(linear, log, 0.5);
    const plotArea = Rect.fromLTWH(0, 0, 100, 300);
    final canvas = TestRecordingCanvas();

    const CartesianAxis.left(title: 'Cells').paint(canvas, switching, plotArea);

    // Not faded: one axis, not two half-visible ones.
    expect(
      canvas.invocations.where(
        (invocation) => invocation.invocation.memberName == #saveLayer,
      ),
      isEmpty,
    );
    // Each tick is where the blend puts its value, the ticks of both scales
    // sharing the room. Linear 0 has no place on a log scale: it is left out.
    final tickStarts = [
      for (final invocation in canvas.invocations)
        if (invocation.invocation.memberName == #drawLine)
          invocation.invocation.positionalArguments[0] as Offset,
    ];
    final pixelsOf = [
      for (final ticks in [
        [200.0, 400.0, 600.0, 800.0, 1000.0],
        [1.0, 10.0, 100.0, 1000.0],
      ])
        [for (final tick in ticks) switching.project(0, tick, plotArea)],
    ];
    for (final pixels in pixelsOf) {
      expect(
        tickStarts.where(
          (start) => pixels.any((pixel) => (pixel - start).distance < 1e-6),
        ),
        isNotEmpty,
      );
    }
    expect(
      tickStarts.where(
        (start) => !pixelsOf
            .expand((pixels) => pixels)
            .any((pixel) => (pixel - start).distance < 1e-6),
      ),
      isEmpty,
    );
    // One axis line, along the plot: for the linear scale too, along the
    // frame of the log one, whose bottom (1) the blend puts a fraction of a
    // pixel above the bottom of the plot.
    final axisLine = canvas.invocations
        .singleWhere(
          (invocation) => invocation.invocation.memberName == #drawPath,
        )
        .invocation
        .positionalArguments[0] as Path;
    expect(axisLine.getBounds().left, closeTo(0, 0.01));
    expect(axisLine.getBounds().height, closeTo(300, 0.2));
  });
}
