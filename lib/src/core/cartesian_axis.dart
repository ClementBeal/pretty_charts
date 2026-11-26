import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'axis_labels.dart';
import 'blended_coord.dart';
import 'cartesian.dart';
import 'core.dart';

enum CartesianAxisSide { bottom, left }

/// The axis line, ticks and labels on one side of a [Cartesian] plot.
///
/// In another coord it draws nothing and needs no room. While the chart
/// morphs between a [Cartesian] and another coord, it fades in or out.
///
/// ```dart
/// Chart(
///   coord: Cartesian(x: LinearScale(0, 10), y: LinearScale(0, 1)),
///   axes: [CartesianAxis.bottom(), CartesianAxis.left()],
///   layers: [...],
/// )
/// ```
final class CartesianAxis extends ChartAxis {
  /// Shows the x scale under the plot.
  const CartesianAxis.bottom({this.tickCount = 5, this.formatLabel})
      : side = CartesianAxisSide.bottom;

  /// Shows the y scale left of the plot.
  const CartesianAxis.left({this.tickCount = 5, this.formatLabel})
      : side = CartesianAxisSide.left;

  final CartesianAxisSide side;

  /// Approximate number of ticks: the scale picks round values near it.
  final int tickCount;

  /// Writes the labels; by default, the tick values.
  final TickFormat? formatLabel;

  static const _tickLength = 5.0;
  static const _labelGap = 3.0;

  @override
  EdgeInsets measure(Coord coord) {
    final cartesian = findCoord<Cartesian>(coord)?.coord;
    if (cartesian == null) return EdgeInsets.zero;
    final labels = layoutLabels(_ticks(cartesian), formatLabel);
    final widest = labels.fold(0.0, (width, l) => math.max(width, l.width));
    final tallest = labels.fold(0.0, (height, l) => math.max(height, l.height));
    disposeLabels(labels);

    // The labels at both ends are centered on their tick, so half of them
    // sticks out of the plot area.
    return switch (side) {
      CartesianAxisSide.bottom => EdgeInsets.only(
          bottom: _tickLength + _labelGap + tallest,
          left: widest / 2,
          right: widest / 2,
        ),
      CartesianAxisSide.left => EdgeInsets.only(
          left: _tickLength + _labelGap + widest,
          top: tallest / 2,
          bottom: tallest / 2,
        ),
    };
  }

  @override
  void paint(Canvas canvas, Coord coord, Rect plotArea) {
    final found = findCoord<Cartesian>(coord);
    if (found == null || found.opacity == 0) return;
    final (coord: cartesian, :opacity) = found;
    final ticks = _ticks(cartesian);
    final labels = layoutLabels(ticks, formatLabel);

    final fading = opacity < 1;
    if (fading) {
      canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    }

    final linePaint = Paint()
      ..color = axisColor
      ..strokeWidth = 1;

    switch (side) {
      case CartesianAxisSide.bottom:
        canvas.drawLine(plotArea.bottomLeft, plotArea.bottomRight, linePaint);
        for (var i = 0; i < ticks.length; i++) {
          final x = cartesian.xToPixel(ticks[i], plotArea);
          canvas.drawLine(
            Offset(x, plotArea.bottom),
            Offset(x, plotArea.bottom + _tickLength),
            linePaint,
          );
          labels[i].paint(
            canvas,
            Offset(
              x - labels[i].width / 2,
              plotArea.bottom + _tickLength + _labelGap,
            ),
          );
        }
      case CartesianAxisSide.left:
        canvas.drawLine(plotArea.bottomLeft, plotArea.topLeft, linePaint);
        for (var i = 0; i < ticks.length; i++) {
          final y = cartesian.yToPixel(ticks[i], plotArea);
          canvas.drawLine(
            Offset(plotArea.left - _tickLength, y),
            Offset(plotArea.left, y),
            linePaint,
          );
          labels[i].paint(
            canvas,
            Offset(
              plotArea.left - _tickLength - _labelGap - labels[i].width,
              y - labels[i].height / 2,
            ),
          );
        }
    }
    if (fading) canvas.restore();
    disposeLabels(labels);
  }

  List<double> _ticks(Cartesian cartesian) => switch (side) {
        CartesianAxisSide.bottom => cartesian.x,
        CartesianAxisSide.left => cartesian.y,
      }
          .ticks(tickCount);
}
