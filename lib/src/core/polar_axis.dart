import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'axis_labels.dart';
import 'core.dart';
import 'polar.dart';

/// The grid of a [Polar] plot: a circle for each radius tick, a spoke for each
/// angle tick, and their labels.
///
/// In another coord it draws nothing and needs no room. While the chart
/// morphs between a [Polar] and another coord, it fades in or out.
///
/// ```dart
/// Chart(
///   coord: Polar(angle: LinearScale(0, 12), radius: LinearScale(0, 30)),
///   axes: [PolarAxis(formatAngleLabel: (month) => months[month.round()])],
///   layers: [...],
/// )
/// ```
final class PolarAxis extends ChartAxis {
  const PolarAxis({
    this.angleTickCount = 12,
    this.radiusTickCount = 4,
    this.formatAngleLabel,
    this.formatRadiusLabel,
  });

  /// Approximate number of spokes: the scale picks round values near it.
  final int angleTickCount;

  /// Approximate number of circles.
  final int radiusTickCount;

  /// Writes the labels around the circle; by default, the scale does.
  final TickFormat? formatAngleLabel;

  /// Writes the labels along the first spoke; by default, the scale does.
  final TickFormat? formatRadiusLabel;

  static const _labelGap = 4.0;

  @override
  EdgeInsets measure(Coord coord) {
    var (widest, tallest) = (0.0, 0.0);
    for (final (coord: polar, opacity: _) in findCoords<Polar>(coord)) {
      final labels =
          layoutLabels(_angleTicks(polar), polar.angle, formatAngleLabel);
      for (final label in labels) {
        widest = math.max(widest, label.width);
        tallest = math.max(tallest, label.height);
      }
      disposeLabels(labels);
    }
    if (widest == 0) return EdgeInsets.zero;

    // The angle labels go around the circle, outside of it.
    return EdgeInsets.symmetric(
      horizontal: _labelGap + widest,
      vertical: _labelGap + tallest,
    );
  }

  @override
  void paint(Canvas canvas, Coord coord, Rect plotArea) {
    for (final (coord: polar, :opacity) in findCoords<Polar>(coord)) {
      if (opacity == 0) continue;
      final fading = opacity < 1;
      if (fading) {
        canvas.saveLayer(
          null,
          Paint()..color = Color.fromRGBO(0, 0, 0, opacity),
        );
      }
      _paint(canvas, polar, plotArea);
      if (fading) canvas.restore();
    }
  }

  void _paint(Canvas canvas, Polar polar, Rect plotArea) {
    final center = plotArea.center;
    final maxRadius = polar.maxRadius(plotArea);
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    final radiusTicks = _radiusTicks(polar);
    final radiusLabels =
        layoutLabels(radiusTicks, polar.radius, formatRadiusLabel);
    final firstSpoke = Offset.fromDirection(polar.startAngle);
    for (var i = 0; i < radiusTicks.length; i++) {
      final distance = polar.radiusToPixels(radiusTicks[i], plotArea);
      canvas.drawCircle(center, distance, gridPaint);
      // Next to the first spoke, just outside the circle.
      radiusLabels[i].paint(
        canvas,
        center +
            firstSpoke * distance +
            Offset(_labelGap, -radiusLabels[i].height),
      );
    }

    final angleTicks = _angleTicks(polar);
    final angleLabels = layoutLabels(angleTicks, polar.angle, formatAngleLabel);
    for (var i = 0; i < angleTicks.length; i++) {
      final direction =
          Offset.fromDirection(polar.angleToRadians(angleTicks[i]));
      canvas.drawLine(center, center + direction * maxRadius, gridPaint);

      // The side of the label closest to the circle touches its anchor: the
      // bottom of a label at the top, the left side of a label on the right.
      final label = angleLabels[i];
      final anchor = center + direction * (maxRadius + _labelGap);
      label.paint(
        canvas,
        anchor +
            Offset(
              (direction.dx - 1) * label.width / 2,
              (direction.dy - 1) * label.height / 2,
            ),
      );
    }

    disposeLabels(radiusLabels);
    disposeLabels(angleLabels);
  }

  /// Without the tick a full turn away from the first one: the 12 months
  /// end where January starts, and they share a spoke.
  List<double> _angleTicks(Polar polar) => [
        for (final tick in polar.angle.ticks(angleTickCount))
          if (polar.angle.normalize(tick) < 1 - _roundingTolerance) tick,
      ];

  /// Without the circle of radius 0 at the center.
  List<double> _radiusTicks(Polar polar) => [
        for (final tick in polar.radius.ticks(radiusTickCount))
          if (polar.radius.normalize(tick) > _roundingTolerance) tick,
      ];

  /// Far below a pixel, far above the rounding errors of a double.
  static const _roundingTolerance = 1e-9;
}
