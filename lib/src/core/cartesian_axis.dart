import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'axis_labels.dart';
import 'cartesian.dart';
import 'core.dart';
import 'mark_painting.dart';

enum CartesianAxisSide { bottom, left }

/// The axis line, ticks, labels and [title] on one side of a [Cartesian]
/// plot, and optionally a [grid] across it.
///
/// In another coord it draws nothing and needs no room. While the chart
/// morphs between a [Cartesian] and another coord, it bends with the marks as
/// it fades in or out: rolling into a Polar, the x axis curls into a circle
/// and its grid lines turn into spokes. Between two scales that cannot be
/// interpolated (linear and logarithmic), it stays one axis: the ticks of both
/// scales move with the data, and the labels of the new scale take the room
/// as it frees up.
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
    final shown = findCoords<Cartesian>(coord);
    // Fading out as the chart morphs into another kind of coord.
    final visibility = shown.fold(0.0, (sum, shown) => sum + shown.opacity);
    if (visibility == 0) return;
    final fading = visibility < 1;
    if (fading) {
      canvas.saveLayer(
        null,
        Paint()..color = Color.fromRGBO(0, 0, 0, visibility),
      );
    }
    _paint(
      canvas,
      [
        for (final (coord: cartesian, :opacity) in shown)
          (cartesian: cartesian, weight: opacity / visibility),
      ],
      coord,
      plotArea,
    );
    if (fading) canvas.restore();
  }

  /// Draws the axis through [coord], the coord on screen: the one Cartesian
  /// [shown] when the chart is still, a morph otherwise. The axis then bends
  /// with the marks and its ticks move with the data: rolling into a Polar,
  /// the x axis curls into a circle and its grid lines become spokes.
  ///
  /// Between two Cartesians whose scales cannot be interpolated (linear and
  /// logarithmic), it stays one axis: the ticks of both scales move with the
  /// data, and their labels share the room, those of the scale with the most
  /// [weight] first. As the new scale takes over, its labels take the place
  /// of the old ones.
  void _paint(
    Canvas canvas,
    List<({Cartesian cartesian, double weight})> shown,
    Coord coord,
    Rect plotArea,
  ) {
    final byWeight = [...shown]..sort((a, b) => b.weight.compareTo(a.weight));
    final frame = _frame(
      [for (final (:cartesian, weight: _) in byWeight) cartesian],
      coord,
      plotArea,
    );
    if (frame == null) return;
    final labelCanvas = LabelCanvas(canvas);
    final linePaint = Paint()
      ..color = axisColor
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    Offset pixel(double alongValue, double acrossValue) {
      final (first, second) = _point(alongValue, acrossValue);
      return coord.project(first, second, plotArea);
    }

    // Away from the plot, across the axis: down for the bottom axis.
    Offset outwardAt(double alongValue) =>
        directionBetween(
          pixel(alongValue, frame.inside),
          pixel(alongValue, frame.at),
        ) ??
        _outward;

    final scales = [
      for (final (:cartesian, :weight) in byWeight)
        if (_scale(cartesian).ticks(tickCount) case final ticks)
          (
            ticks: ticks,
            labels: _layoutLabels(cartesian, ticks),
            weight: weight,
          ),
    ];

    // First, so that the labels leave it room: between two scales, those of
    // both are shown, and reach further than the title expects.
    final title = _layoutTitle();
    if (title != null) {
      // Beyond the labels, between those of the two scales so that it moves
      // smoothly from one to the other. They reach further across a vertical
      // axis, where their width is across it, than across a horizontal one.
      var (widest, tallest) = (0.0, 0.0);
      for (final (ticks: _, :labels, :weight) in scales) {
        final largest = _largest(labels);
        widest += weight * largest.widest;
        tallest += weight * largest.tallest;
      }
      final middle = frame.along.denormalize(0.5);
      final anchor = pixel(middle, frame.at);
      final outward = outwardAt(middle);
      final alongAxis = directionBetween(
            anchor,
            pixel(frame.along.denormalize(0.5 + _nudge), frame.at),
          ) ??
          _alongAxis;
      final labelsDepth =
          outward.dx.abs() * widest + outward.dy.abs() * tallest;
      // Along the axis: the left title reads from bottom to top.
      labelCanvas.paintRotated(
        title,
        anchor +
            outward *
                (_tickLength +
                    _labelGap +
                    labelsDepth +
                    _titleGap +
                    title.height / 2),
        readableAngle(alongAxis),
      );
      title.dispose();
    }

    for (final (:ticks, :labels, :weight) in scales) {
      final gridPaint = Paint()
        ..color = gridColor.withValues(alpha: weight)
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke;

      for (var i = 0; i < ticks.length; i++) {
        final anchor = pixel(ticks[i], frame.at);
        // Beyond the end of the axis, like a tick of a linear scale above the
        // top of the logarithmic one it is morphing into, or with no place.
        if (!plotArea.inflate(_onEdge).contains(anchor)) continue;
        if (grid) {
          canvas
            ..save()
            ..clipRect(plotArea.inflate(_onEdge))
            ..drawPath(
              projectLine(
                coord,
                plotArea,
                _point(ticks[i], frame.at),
                _point(ticks[i], frame.far),
              ),
              gridPaint,
            )
            ..restore();
        }
        final outward = outwardAt(ticks[i]);
        final painted = labelCanvas.paintBeside(
          labels[i],
          anchor + outward * (_tickLength + _labelGap),
          outward,
        );
        if (painted) {
          canvas.drawLine(anchor, anchor + outward * _tickLength, linePaint);
        }
      }
      disposeLabels(labels);
    }
    // Between two scales, the ends of either may be beyond the plot: the
    // axis line stops at its edges.
    canvas
      ..save()
      ..clipRect(plotArea.inflate(_onEdge))
      ..drawPath(
        projectLine(
          coord,
          plotArea,
          _point(frame.start, frame.at),
          _point(frame.end, frame.at),
        ),
        linePaint,
      )
      ..restore();
  }

  /// Where the axis lies, as data values: from [start] to [end] along it, at
  /// [at] on the other scale. [inside] is a little inside the plot, [far] the
  /// opposite edge, where the grid ends. [along] is the scale of the axis the
  /// title is in the middle of.
  ///
  /// The edge is that of the first of [cartesians] whose edge can be placed in
  /// [coord]: during a morph from a linear scale to a logarithmic one, 0 has
  /// no place, and the axis lies along the edge of the logarithmic one. The
  /// ends and the opposite edge are the furthest of all: one scale may end
  /// before the plot does, the other one after.
  ({
    Scale along,
    double start,
    double end,
    double at,
    double inside,
    double far,
  })? _frame(List<Cartesian> cartesians, Coord coord, Rect plotArea) {
    Offset pixel(double alongValue, double acrossValue) {
      final (first, second) = _point(alongValue, acrossValue);
      return coord.project(first, second, plotArea);
    }

    bool placeable(double alongValue, double acrossValue) =>
        pixel(alongValue, acrossValue).isFinite;

    for (final candidate in cartesians) {
      final (along, across) = (_scale(candidate), _acrossScale(candidate));
      final at = across.denormalize(0);
      final middle = along.denormalize(0.5);
      if (!placeable(middle, at)) continue;
      final ends = [
        for (final cartesian in cartesians)
          for (final position in [0.0, 1.0])
            if (_scale(cartesian).denormalize(position) case final end
                when placeable(end, at))
              end,
      ]..sort();
      final fars = [
        for (final cartesian in cartesians)
          if (_acrossScale(cartesian).denormalize(1) case final far
              when placeable(middle, far))
            far,
      ];
      final atPixel = pixel(middle, at);
      double distanceTo(double far) => (pixel(middle, far) - atPixel).distance;

      return (
        along: along,
        start: ends.first,
        end: ends.last,
        at: at,
        inside: across.denormalize(_nudge),
        far: fars.reduce((a, b) => distanceTo(a) >= distanceTo(b) ? a : b),
      );
    }
    return null;
  }

  /// A step along a scale, as a fraction of it, to tell which way it goes on
  /// screen.
  static const _nudge = 0.01;

  /// How far beyond the plot area something on its edge may be, in pixels:
  /// half the width of a line, and rounding errors.
  static const _onEdge = 1.0;

  /// The data point at [alongValue] on this axis and [acrossValue] on the
  /// other one.
  (double, double) _point(double alongValue, double acrossValue) =>
      switch (side) {
        CartesianAxisSide.bottom => (alongValue, acrossValue),
        CartesianAxisSide.left => (acrossValue, alongValue),
      };

  /// When the pixels say nothing, the directions in a [Cartesian].
  Offset get _outward => switch (side) {
        CartesianAxisSide.bottom => const Offset(0, 1),
        CartesianAxisSide.left => const Offset(-1, 0),
      };

  Offset get _alongAxis => switch (side) {
        CartesianAxisSide.bottom => const Offset(1, 0),
        CartesianAxisSide.left => const Offset(0, -1),
      };

  Scale _acrossScale(Cartesian cartesian) => switch (side) {
        CartesianAxisSide.bottom => cartesian.y,
        CartesianAxisSide.left => cartesian.x,
      };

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
