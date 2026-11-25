import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'cartesian.dart';
import 'core.dart';

enum CartesianAxisSide { bottom, left }

/// The axis line, ticks and labels on one side of a [Cartesian] plot.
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
  const CartesianAxis.bottom({this.tickCount = 5})
      : side = CartesianAxisSide.bottom;

  /// Shows the y scale left of the plot.
  const CartesianAxis.left({this.tickCount = 5})
      : side = CartesianAxisSide.left;

  final CartesianAxisSide side;

  /// Approximate number of ticks: the scale picks round values near it.
  final int tickCount;

  static const _color = Color(0xFF424242);
  static const _labelStyle = TextStyle(color: _color, fontSize: 12);
  static const _tickLength = 5.0;
  static const _labelGap = 3.0;

  @override
  EdgeInsets measure(Coord coord) {
    final (:ticks, :labels) = _layoutTicks(_cartesianOf(coord));
    final widest = labels.fold(0.0, (width, l) => math.max(width, l.width));
    final tallest = labels.fold(0.0, (height, l) => math.max(height, l.height));
    _dispose(labels);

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
    final cartesian = _cartesianOf(coord);
    final (:ticks, :labels) = _layoutTicks(cartesian);
    final linePaint = Paint()
      ..color = _color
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
    _dispose(labels);
  }

  ({List<double> ticks, List<TextPainter> labels}) _layoutTicks(
    Cartesian cartesian,
  ) {
    final scale = switch (side) {
      CartesianAxisSide.bottom => cartesian.x,
      CartesianAxisSide.left => cartesian.y,
    };
    final ticks = scale.ticks(tickCount);
    final decimals = _decimalsToShow(ticks);
    final labels = [
      for (final tick in ticks)
        TextPainter(
          text: TextSpan(
            text: tick.toStringAsFixed(decimals),
            style: _labelStyle,
          ),
          textDirection: TextDirection.ltr,
        )..layout(),
    ];
    return (ticks: ticks, labels: labels);
  }

  /// Just enough decimals to tell two consecutive ticks apart: 0 for a step of
  /// 2, 1 for a step of 0.2, 2 for a step of 0.05.
  static int _decimalsToShow(List<double> ticks) {
    if (ticks.length < 2) return 0;
    final step = ticks[1] - ticks[0];
    return step >= 1 ? 0 : (-math.log(step) / math.ln10).ceil();
  }

  static void _dispose(List<TextPainter> labels) {
    for (final label in labels) {
      label.dispose();
    }
  }

  static Cartesian _cartesianOf(Coord coord) => switch (coord) {
        Cartesian() => coord,
        _ => throw ArgumentError(
            'CartesianAxis needs a Cartesian coord, got ${coord.runtimeType}',
          ),
      };
}
