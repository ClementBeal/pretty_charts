import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'axis_labels.dart';
import 'core.dart';
import 'linear_scale.dart';
import 'mark_painting.dart';
import 'ternary.dart';

/// The outline of a [Ternary] plot, its grid, the share of each part along
/// a side, and the name of the part of each corner.
///
/// Each part has its labels on one side, growing towards its corner: the
/// part of the top corner on the left side, that of the left corner along
/// the bottom, that of the right corner on the right side. A grid line
/// joins the points with the same share of a part, parallel to the side
/// facing its corner.
///
/// In another coord it draws nothing and needs no room. While the chart
/// morphs between a [Ternary] and another coord, it moves with the marks as
/// it fades in or out.
///
/// ```dart
/// Chart(
///   coord: Ternary(total: 100),
///   axes: [TernaryAxis(top: 'Clay', left: 'Sand', right: 'Silt')],
///   layers: [...],
/// )
/// ```
final class TernaryAxis extends ChartAxis {
  const TernaryAxis({
    this.top,
    this.left,
    this.right,
    this.tickCount = 5,
    this.formatLabel,
    this.grid = true,
  });

  /// The name of the part of the top corner, written above it.
  final String? top;

  /// The name of the part of the bottom left corner, written below it.
  final String? left;

  /// The name of the part of the bottom right corner, written below it.
  final String? right;

  /// Approximate number of ticks along each side: the scale from 0 to the
  /// total picks round values near it.
  final int tickCount;

  /// Writes the labels, `(share) => '${share.round()} %'`; by default, the
  /// scale from 0 to the total does.
  final TickFormat? formatLabel;

  /// Whether to draw a line across the triangle at each tick.
  final bool grid;

  static const _gap = 4.0;

  /// A step towards the inside of the triangle, as a fraction of the total,
  /// to tell which way is out on screen.
  static const _nudge = 0.01;

  @override
  EdgeInsets measure(Coord coord) {
    var margins = EdgeInsets.zero;
    for (final (coord: ternary, opacity: _) in findCoords<Ternary>(coord)) {
      final labels = [
        for (final part in _parts(ternary)) ..._layoutLabels(part),
      ];
      var (widest, tallest) = (0.0, 0.0);
      for (final label in labels) {
        widest = math.max(widest, label.width);
        tallest = math.max(tallest, label.height);
      }
      disposeLabels(labels);
      final (top, left, right) = _layoutTitles();

      // The labels of the slanted sides stick out sideways, those of the
      // bottom side downwards. The titles of the bottom corners go below and
      // beyond them.
      final needed = EdgeInsets.fromLTRB(
        _gap + math.max(widest, left?.width ?? 0),
        top == null ? tallest / 2 : _gap + top.height,
        _gap + math.max(widest, right?.width ?? 0),
        _gap +
            math.max(
              tallest,
              math.max(left?.height ?? 0, right?.height ?? 0),
            ),
      );
      for (final title in [top, left, right]) {
        title?.dispose();
      }
      margins = EdgeInsets.fromLTRB(
        math.max(margins.left, needed.left),
        math.max(margins.top, needed.top),
        math.max(margins.right, needed.right),
        math.max(margins.bottom, needed.bottom),
      );
    }
    return margins;
  }

  @override
  void paint(Canvas canvas, Coord coord, Rect plotArea) => _paintFading(
        canvas,
        coord,
        (ternary) => _paint(canvas, ternary, coord, plotArea),
      );

  /// The outline goes over the marks: regions filling the triangle up to
  /// its sides would cover half of it.
  @override
  void paintOver(Canvas canvas, Coord coord, Rect plotArea) => _paintFading(
        canvas,
        coord,
        (ternary) {
          Path line((double, double) from, (double, double) to) =>
              projectLine(coord, plotArea, from, to);
          final (:top, :left, :right) = _corners(ternary);
          canvas.drawPath(
            line(top, left)
              ..addPath(line(left, right), Offset.zero)
              ..addPath(line(right, top), Offset.zero),
            Paint()
              ..color = axisColor
              ..strokeWidth = 1
              ..style = PaintingStyle.stroke,
          );
        },
      );

  /// Calls [paint] with each [Ternary] that [coord] shows, faded as much as
  /// it is.
  void _paintFading(
    Canvas canvas,
    Coord coord,
    void Function(Ternary ternary) paint,
  ) {
    for (final (coord: ternary, :opacity) in findCoords<Ternary>(coord)) {
      if (opacity == 0) continue;
      final fading = opacity < 1;
      if (fading) {
        canvas.saveLayer(
          null,
          Paint()..color = Color.fromRGBO(0, 0, 0, opacity),
        );
      }
      paint(ternary);
      if (fading) canvas.restore();
    }
  }

  /// Draws the axis of [ternary] through [coord], the coord on screen:
  /// [ternary] itself when the chart is still, a morph otherwise.
  void _paint(Canvas canvas, Ternary ternary, Coord coord, Rect plotArea) {
    final parts = _parts(ternary);
    if (grid) {
      final gridPaint = Paint()
        ..color = gridColor
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke;
      for (final part in parts) {
        for (final tick in part.ticks) {
          final (from, to) = part.gridLine(tick);
          canvas.drawPath(projectLine(coord, plotArea, from, to), gridPaint);
        }
      }
    }

    final labelCanvas = LabelCanvas(canvas);
    void paintBeside(TextPainter label, _Beside beside) {
      final (:edge, :inside) = beside;
      final anchor = coord.project(edge.$1, edge.$2, plotArea);
      final direction = directionBetween(
        coord.project(inside.$1, inside.$2, plotArea),
        anchor,
      );
      if (!anchor.isFinite || direction == null) return;
      labelCanvas.paintBeside(label, anchor + direction * _gap, direction);
    }

    // The titles first: they are worth more than a tick label.
    final (top, left, right) = _layoutTitles();
    final corners = _corners(ternary);
    final middle = (
      ternary.minRight + ternary.span / 3,
      ternary.minTop + ternary.span / 3,
    );
    for (final (title, corner) in [
      (top, corners.top),
      (left, corners.left),
      (right, corners.right),
    ]) {
      if (title == null) continue;
      // A step from the corner towards the middle of the triangle.
      final inside = (
        corner.$1 + (middle.$1 - corner.$1) * _nudge,
        corner.$2 + (middle.$2 - corner.$2) * _nudge,
      );
      paintBeside(title, (edge: corner, inside: inside));
      title.dispose();
    }

    for (final part in parts) {
      final labels = _layoutLabels(part);
      for (final (i, tick) in part.ticks.indexed) {
        paintBeside(labels[i], part.label(tick));
      }
      disposeLabels(labels);
    }
  }

  /// The corners of the triangle [ternary] shows, as data points.
  static ({(double, double) top, (double, double) left, (double, double) right})
      _corners(Ternary ternary) {
    final Ternary(:total, :minRight, :minTop, :minLeft) = ternary;
    return (
      top: (minRight, total - minRight - minLeft),
      left: (minRight, minTop),
      right: (total - minTop - minLeft, minTop),
    );
  }

  /// The three parts of [ternary], in the order of the sides their labels
  /// are on: the top part on the left side, the left part along the bottom,
  /// the right part on the right side.
  ///
  /// Each grid line joins two sides, the share of its part staying the
  /// same. Each side faces a corner: a step inside is a step towards it,
  /// taken from the two other parts.
  List<_Part> _parts(Ternary ternary) {
    final Ternary(:total, :minRight, :minTop, :minLeft, :span) = ternary;
    final nudge = span * _nudge;
    _Part part(
      double min,
      ((double, double), (double, double)) Function(double share) gridLine,
      _Beside Function(double share) label,
    ) {
      final scale = LinearScale(min, min + span);
      // Without the ends, which are at the corners: their titles say it.
      final tolerance = span * _roundingTolerance;
      return (
        scale: scale,
        ticks: [
          for (final tick in scale.ticks(tickCount))
            if (tick > min + tolerance && tick < min + span - tolerance) tick,
        ],
        gridLine: gridLine,
        label: label,
      );
    }

    return [
      part(
        minTop,
        (top) => ((minRight, top), (total - top - minLeft, top)),
        (top) => (
          edge: (minRight, top),
          inside: (minRight + nudge, top - nudge / 2)
        ),
      ),
      part(
        minLeft,
        (left) => (
          (minRight, total - left - minRight),
          (total - left - minTop, minTop),
        ),
        (left) => (
          edge: (total - left - minTop, minTop),
          inside: (total - left - minTop - nudge / 2, minTop + nudge),
        ),
      ),
      part(
        minRight,
        (right) => ((right, minTop), (right, total - right - minLeft)),
        (right) => (
          edge: (right, total - right - minLeft),
          inside: (right - nudge / 2, total - right - minLeft - nudge / 2),
        ),
      ),
    ];
  }

  List<TextPainter> _layoutLabels(_Part part) =>
      layoutLabels(part.ticks, part.scale, formatLabel);

  (TextPainter?, TextPainter?, TextPainter?) _layoutTitles() {
    TextPainter? layout(String? title) =>
        title == null ? null : layoutText(title, axisTitleStyle);
    return (layout(top), layout(left), layout(right));
  }

  /// Far below a pixel, far above the rounding errors of a double.
  static const _roundingTolerance = 1e-9;
}

/// Where a label goes: beyond [edge], a point of a side, away from [inside],
/// a point a step inside the triangle.
typedef _Beside = ({(double, double) edge, (double, double) inside});

/// One part of a ternary: the [scale] of its share from the side facing its
/// corner to the corner, its [ticks], the ends of the [gridLine] at a share,
/// and where its [label] goes.
typedef _Part = ({
  LinearScale scale,
  List<double> ticks,
  ((double, double), (double, double)) Function(double share) gridLine,
  _Beside Function(double share) label,
});
