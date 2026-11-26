import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'axis_labels.dart';
import 'core.dart';
import 'mark_painting.dart';
import 'polar.dart';

/// The grid of a [Polar] plot: a circle for each radius tick, a spoke for each
/// angle tick, and their labels.
///
/// In another coord it draws nothing and needs no room. While the chart
/// morphs between a [Polar] and another coord, it bends with the marks as
/// it fades in or out: unrolling into a Cartesian, the circles open into
/// horizontal lines and the spokes straighten.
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

  /// A step along a scale, as a fraction of it, to tell which way it goes on
  /// screen.
  static const _nudge = 0.01;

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
      _paint(canvas, polar, coord, plotArea);
      if (fading) canvas.restore();
    }
  }

  /// Draws the grid of [polar] through [coord], the coord on screen: [polar]
  /// itself when the chart is still, a morph otherwise. The grid then bends
  /// with the marks: unrolling into a Cartesian, the circles open into
  /// horizontal lines and the spokes straighten into vertical ones.
  void _paint(Canvas canvas, Polar polar, Coord coord, Rect plotArea) {
    final labelCanvas = LabelCanvas(canvas);
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    final (firstAngle, lastAngle) =
        (polar.angle.denormalize(0), polar.angle.denormalize(1));
    final (center, edge) =
        (polar.radius.denormalize(0), polar.radius.denormalize(1));

    final radiusTicks = _radiusTicks(polar);
    final radiusLabels =
        layoutLabels(radiusTicks, polar.radius, formatRadiusLabel);
    for (var i = 0; i < radiusTicks.length; i++) {
      final radius = radiusTicks[i];
      canvas.drawPath(
        projectLine(coord, plotArea, (firstAngle, radius), (lastAngle, radius)),
        gridPaint,
      );
      // Next to the first spoke, just outside the circle.
      final start = coord.project(firstAngle, radius, plotArea);
      if (!start.isFinite) continue;
      labelCanvas.paintAt(
        radiusLabels[i],
        start + Offset(_labelGap, -radiusLabels[i].height),
      );
    }

    final angleTicks = _angleTicks(polar);
    final angleLabels = layoutLabels(angleTicks, polar.angle, formatAngleLabel);
    final nearEdge = polar.radius.denormalize(1 - _nudge);
    for (var i = 0; i < angleTicks.length; i++) {
      final angle = angleTicks[i];
      canvas.drawPath(
        projectLine(coord, plotArea, (angle, center), (angle, edge)),
        gridPaint,
      );

      // Beyond the end of the spoke, the side of the label closest to it
      // touching it: the bottom of a label at the top, the left side of a
      // label on the right.
      final end = coord.project(angle, edge, plotArea);
      if (!end.isFinite) continue;
      final outward =
          directionBetween(coord.project(angle, nearEdge, plotArea), end) ??
              const Offset(0, -1);
      labelCanvas.paintBeside(
        angleLabels[i],
        end + outward * _labelGap,
        outward,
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
