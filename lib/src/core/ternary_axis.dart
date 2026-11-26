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
      final labels = _layoutTickLabels(ternary);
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
          final total = ternary.total;
          Path line((double, double) from, (double, double) to) =>
              projectLine(coord, plotArea, from, to);
          canvas.drawPath(
            line((0, total), (0, 0))
              ..addPath(line((0, 0), (total, 0)), Offset.zero)
              ..addPath(line((total, 0), (0, total)), Offset.zero),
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
    final total = ternary.total;
    Path line((double, double) from, (double, double) to) =>
        projectLine(coord, plotArea, from, to);
    Offset? outward((double, double) inside, (double, double) edge) =>
        directionBetween(
          coord.project(inside.$1, inside.$2, plotArea),
          coord.project(edge.$1, edge.$2, plotArea),
        );

    final ticks = _ticks(ternary);
    if (grid) {
      final gridPaint = Paint()
        ..color = gridColor
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke;
      for (final tick in ticks) {
        canvas
          // The same share of the top corner, then of the left one, then of
          // the right one.
          ..drawPath(line((0, tick), (total - tick, tick)), gridPaint)
          ..drawPath(line((0, total - tick), (total - tick, 0)), gridPaint)
          ..drawPath(line((tick, 0), (tick, total - tick)), gridPaint);
      }
    }
    final labelCanvas = LabelCanvas(canvas);
    void paintBeside(
      TextPainter label,
      (double, double) inside,
      (double, double) edge,
    ) {
      final anchor = coord.project(edge.$1, edge.$2, plotArea);
      final direction = outward(inside, edge);
      if (!anchor.isFinite || direction == null) return;
      labelCanvas.paintBeside(label, anchor + direction * _gap, direction);
    }

    // The titles first: they are worth more than a tick label.
    final (top, left, right) = _layoutTitles();
    final nudge = total * _nudge;
    for (final (title, corner) in [
      (top, (0.0, total)),
      (left, (0.0, 0.0)),
      (right, (total, 0.0)),
    ]) {
      if (title == null) continue;
      // A step from the corner towards the middle of the triangle.
      final inside = (
        corner.$1 + (total / 3 - corner.$1) * _nudge,
        corner.$2 + (total / 3 - corner.$2) * _nudge,
      );
      paintBeside(title, inside, corner);
      title.dispose();
    }

    // Each side faces a corner: a step inside is a step towards it, taken
    // from the two other parts.
    final labels = _layoutTickLabels(ternary);
    for (final (i, tick) in ticks.indexed) {
      // The share of the top corner along the left side.
      paintBeside(labels[i], (nudge, tick - nudge / 2), (0, tick));
      // The share of the left corner along the bottom side.
      paintBeside(
        labels[i],
        (total - tick - nudge / 2, nudge),
        (total - tick, 0),
      );
      // The share of the right corner along the right side.
      paintBeside(
        labels[i],
        (tick - nudge / 2, total - tick - nudge / 2),
        (tick, total - tick),
      );
    }
    disposeLabels(labels);
  }

  /// Without 0 and the total, which are at the corners: their titles say it.
  List<double> _ticks(Ternary ternary) {
    final total = ternary.total;
    final tolerance = total * _roundingTolerance;
    return [
      for (final tick in LinearScale(0, total).ticks(tickCount))
        if (tick > tolerance && tick < total - tolerance) tick,
    ];
  }

  List<TextPainter> _layoutTickLabels(Ternary ternary) => layoutLabels(
        _ticks(ternary),
        LinearScale(0, ternary.total),
        formatLabel,
      );

  (TextPainter?, TextPainter?, TextPainter?) _layoutTitles() {
    TextPainter? layout(String? title) =>
        title == null ? null : layoutText(title, axisTitleStyle);
    return (layout(top), layout(left), layout(right));
  }

  /// Far below a pixel, far above the rounding errors of a double.
  static const _roundingTolerance = 1e-9;
}
