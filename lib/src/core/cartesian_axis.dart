import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'axis_labels.dart';
import 'cartesian.dart';
import 'core.dart';

enum CartesianAxisSide { bottom, left }

/// The axis line, ticks, labels and [title] on one side of a [Cartesian]
/// plot, and optionally a [grid] across it.
///
/// In another coord it draws nothing and needs no room. While the chart
/// morphs between a [Cartesian] and another coord, it fades in or out; between
/// two scales that cannot be interpolated (linear and logarithmic), the old
/// labels fade into the new ones.
///
/// ```dart
/// Chart(
///   coord: Cartesian(x: LinearScale(0, 10), y: LinearScale(0, 1)),
///   axes: [
///     CartesianAxis.bottom(title: 'Time (s)'),
///     CartesianAxis.left(title: 'Speed (m/s)', grid: true),
///   ],
///   layers: [...],
/// )
/// ```
final class CartesianAxis extends ChartAxis {
  /// Shows the x scale under the plot.
  const CartesianAxis.bottom({
    this.tickCount = 5,
    this.formatLabel,
    this.title,
    this.grid = false,
  }) : side = CartesianAxisSide.bottom;

  /// Shows the y scale left of the plot.
  const CartesianAxis.left({
    this.tickCount = 5,
    this.formatLabel,
    this.title,
    this.grid = false,
  }) : side = CartesianAxisSide.left;

  final CartesianAxisSide side;

  /// Approximate number of ticks: the scale picks round values near it.
  final int tickCount;

  /// Writes the labels; by default, the scale does.
  final TickFormat? formatLabel;

  /// Written along the axis, after the labels.
  final String? title;

  /// Whether to draw a line across the plot at each tick.
  final bool grid;

  static const _tickLength = 5.0;
  static const _labelGap = 3.0;
  static const _titleGap = 6.0;

  @override
  EdgeInsets measure(Coord coord) {
    var margins = EdgeInsets.zero;
    for (final (coord: cartesian, opacity: _) in findCoords<Cartesian>(coord)) {
      final needed = _measure(cartesian);
      margins = EdgeInsets.fromLTRB(
        math.max(margins.left, needed.left),
        math.max(margins.top, needed.top),
        math.max(margins.right, needed.right),
        math.max(margins.bottom, needed.bottom),
      );
    }
    return margins;
  }

  EdgeInsets _measure(Cartesian cartesian) {
    final labels = _layoutLabels(cartesian);
    final (:widest, :tallest) = _largest(labels);
    disposeLabels(labels);
    final title = _layoutTitle();
    final titleRoom = title == null ? 0.0 : _titleGap + title.height;
    title?.dispose();

    // The labels at both ends are centered on their tick, so half of them
    // sticks out of the plot area. The left title is turned a quarter turn:
    // its height takes room across.
    return switch (side) {
      CartesianAxisSide.bottom => EdgeInsets.only(
          bottom: _tickLength + _labelGap + tallest + titleRoom,
          left: widest / 2,
          right: widest / 2,
        ),
      CartesianAxisSide.left => EdgeInsets.only(
          left: _tickLength + _labelGap + widest + titleRoom,
          top: tallest / 2,
          bottom: tallest / 2,
        ),
    };
  }

  @override
  void paint(Canvas canvas, Coord coord, Rect plotArea) {
    for (final (coord: cartesian, :opacity) in findCoords<Cartesian>(coord)) {
      if (opacity == 0) continue;
      final fading = opacity < 1;
      if (fading) {
        canvas.saveLayer(
          null,
          Paint()..color = Color.fromRGBO(0, 0, 0, opacity),
        );
      }
      _paint(canvas, cartesian, plotArea);
      if (fading) canvas.restore();
    }
  }

  void _paint(Canvas canvas, Cartesian cartesian, Rect plotArea) {
    final ticks = _scale(cartesian).ticks(tickCount);
    final labels = _layoutLabels(cartesian, ticks);
    final title = _layoutTitle();
    final linePaint = Paint()
      ..color = axisColor
      ..strokeWidth = 1;
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;

    switch (side) {
      case CartesianAxisSide.bottom:
        for (var i = 0; i < ticks.length; i++) {
          final x = cartesian.xToPixel(ticks[i], plotArea);
          if (grid) {
            canvas.drawLine(
              Offset(x, plotArea.top),
              Offset(x, plotArea.bottom),
              gridPaint,
            );
          }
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
        canvas.drawLine(plotArea.bottomLeft, plotArea.bottomRight, linePaint);
        if (title != null) {
          final top = plotArea.bottom +
              _tickLength +
              _labelGap +
              _largest(labels).tallest +
              _titleGap;
          title.paint(
            canvas,
            Offset(plotArea.center.dx - title.width / 2, top),
          );
        }
      case CartesianAxisSide.left:
        for (var i = 0; i < ticks.length; i++) {
          final y = cartesian.yToPixel(ticks[i], plotArea);
          if (grid) {
            canvas.drawLine(
              Offset(plotArea.left, y),
              Offset(plotArea.right, y),
              gridPaint,
            );
          }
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
        canvas.drawLine(plotArea.bottomLeft, plotArea.topLeft, linePaint);
        if (title != null) {
          final centerX = plotArea.left -
              _tickLength -
              _labelGap -
              _largest(labels).widest -
              _titleGap -
              title.height / 2;
          // Read from bottom to top.
          paintRotated(
            canvas,
            title,
            Offset(centerX, plotArea.center.dy),
            -math.pi / 2,
          );
        }
    }
    disposeLabels(labels);
    title?.dispose();
  }

  Scale _scale(Cartesian cartesian) => switch (side) {
        CartesianAxisSide.bottom => cartesian.x,
        CartesianAxisSide.left => cartesian.y,
      };

  List<TextPainter> _layoutLabels(Cartesian cartesian, [List<double>? ticks]) {
    final scale = _scale(cartesian);
    return layoutLabels(ticks ?? scale.ticks(tickCount), scale, formatLabel);
  }

  TextPainter? _layoutTitle() =>
      title == null ? null : layoutText(title!, axisTitleStyle);

  static ({double widest, double tallest}) _largest(List<TextPainter> labels) =>
      (
        widest: labels.fold(0.0, (width, l) => math.max(width, l.width)),
        tallest: labels.fold(0.0, (height, l) => math.max(height, l.height)),
      );
}
