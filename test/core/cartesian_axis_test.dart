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

  test('stays on the edge of the plot between log and linear', () {
    // Incomes: the log scale starts at 1000, the linear one, with its margin,
    // at -20000, where 1000 is well inside the plot.
    const log = Cartesian(x: LogScale(1000, 100000), y: LinearScale(0, 100));
    const linear =
        Cartesian(x: LinearScale(-20000, 120000), y: LinearScale(0, 100));
    const plotArea = Rect.fromLTWH(50, 0, 200, 100);

    // Up to the very end, where the start of the linear scale is a value
    // the log scale puts thousands of times its length away.
    for (final progress in [0.1, 0.5, 0.9, 0.999, 0.99999]) {
      final canvas = TestRecordingCanvas();
      const CartesianAxis.left()
          .paint(canvas, BlendedCoord(log, linear, progress), plotArea);

      final tickStarts = [
        for (final invocation in canvas.invocations)
          if (invocation.invocation.memberName == #drawLine)
            invocation.invocation.positionalArguments[0] as Offset,
      ];
      expect(tickStarts, isNotEmpty);
      for (final start in tickStarts) {
        expect(start.dx, closeTo(plotArea.left, 0.01), reason: '$progress');
      }
    }
  });

  test('fades a tick the other scale cannot place in and out where it is', () {
    // Linear 0 and -20000 have no place on the log scale.
    const log = Cartesian(x: LogScale(1000, 100000), y: LinearScale(0, 100));
    const linear =
        Cartesian(x: LinearScale(-20000, 120000), y: LinearScale(0, 100));
    const plotArea = Rect.fromLTWH(0, 0, 140, 100);

    for (final progress in [0.2, 0.8]) {
      final canvas = TestRecordingCanvas();
      const CartesianAxis.bottom(grid: true)
          .paint(canvas, BlendedCoord(log, linear, progress), plotArea);

      // The grid line of 0, at 20 pixels in the linear scale, as visible as
      // the linear scale is.
      final gridAtZero = [
        for (final invocation in canvas.invocations)
          if (invocation.invocation.memberName == #drawPath &&
              (invocation.invocation.positionalArguments[0] as Path)
                  .getBounds()
                  .center
                  .dx
                  .isCloseTo(20))
            invocation.invocation.positionalArguments[1] as Paint,
      ];
      expect(gridAtZero, hasLength(1), reason: '$progress');
      expect(gridAtZero.single.color.a, closeTo(progress, 0.01));
    }
  });

  test('stays one axis between linear and log, its ticks moving with the data',
      () {
    const linear = Cartesian(x: LinearScale(0, 10), y: LinearScale(0, 1000));
    const log = Cartesian(x: LinearScale(0, 10), y: LogScale(1, 1000));
    const switching = BlendedCoord(linear, log, 0.5);
    const plotArea = Rect.fromLTWH(0, 0, 100, 300);
    final canvas = TestRecordingCanvas();

    const axis = CartesianAxis.left(title: 'Cells');
    axis
      ..paint(canvas, switching, plotArea)
      // The axis line, over the marks.
      ..paintOver(canvas, switching, plotArea);

    // Not faded: one axis, not two half-visible ones.
    expect(
      canvas.invocations.where(
        (invocation) => invocation.invocation.memberName == #saveLayer,
      ),
      isEmpty,
    );
    // Each tick is where the blend puts its value, the ticks of both scales
    // sharing the room. Linear 0 has no place on a log scale: it stays where
    // the linear scale puts it, at the bottom.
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
      [linear.project(0, 0, plotArea)],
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

extension on double {
  bool isCloseTo(double other) => (this - other).abs() < 0.01;
}
