import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'axis_labels.dart';
import 'cartesian.dart';
import 'core.dart';
import 'mark_painting.dart';

enum CartesianAxisSide { bottom, left, top, right }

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
    this.tickValues,
    this.formatLabel,
    this.title,
    this.grid = false,
  }) : side = CartesianAxisSide.bottom;

  /// Shows the y scale left of the plot.
  const CartesianAxis.left({
    this.tickCount = 5,
    this.tickValues,
    this.formatLabel,
    this.title,
    this.grid = false,
  }) : side = CartesianAxisSide.left;

  /// Shows the x scale above the plot, like a second scale: with
  /// [tickValues] at the places of the x scale, and [formatLabel] writing
  /// what they stand for there.
  const CartesianAxis.top({
    this.tickCount = 5,
    this.tickValues,
    this.formatLabel,
    this.title,
    this.grid = false,
  }) : side = CartesianAxisSide.top;

  /// Shows the y scale right of the plot: see [CartesianAxis.top].
  const CartesianAxis.right({
    this.tickCount = 5,
    this.tickValues,
    this.formatLabel,
    this.title,
    this.grid = false,
  }) : side = CartesianAxisSide.right;

  final CartesianAxisSide side;

  /// Approximate number of ticks: the scale picks round values near it.
  final int tickCount;

  /// Where the ticks are, instead of the round values the scale picks near
  /// [tickCount]: whole numbers, for instance. Those outside the scale are
  /// not drawn.
  final List<double>? tickValues;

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
      CartesianAxisSide.top => EdgeInsets.only(
          top: _tickLength + _labelGap + tallest + titleRoom,
          left: widest / 2,
          right: widest / 2,
        ),
      CartesianAxisSide.right => EdgeInsets.only(
          right: _tickLength + _labelGap + widest + titleRoom,
          top: tallest / 2,
          bottom: tallest / 2,
        ),
    };
  }

  @override
  void paint(Canvas canvas, Coord coord, Rect plotArea) => _paintFading(
        canvas,
        coord,
        plotArea,
        (byWeight, place) => _paint(canvas, byWeight, place, plotArea),
      );

  /// The axis line goes over the marks: bars standing on it would cover
  /// half of it.
  @override
  void paintOver(Canvas canvas, Coord coord, Rect plotArea) => _paintFading(
        canvas,
        coord,
        plotArea,
        // Between two scales, the ends of either may be beyond the plot: the
        // axis line stops at its edges.
        (_, place) => canvas
          ..save()
          ..clipRect(plotArea.inflate(_onEdge))
          ..drawPath(place.line, _linePaint)
          ..restore(),
      );

  /// Calls [paint] with the Cartesians [coord] shows, the one most shown
  /// first, and where the axis lies through [coord], faded out as the chart
  /// morphs into another kind of coord.
  ///
  /// The axis bends with the marks: rolling into a Polar, the x axis curls
  /// into a circle and its grid lines become spokes. Between two Cartesians
  /// whose scales cannot be interpolated (linear and logarithmic), it stays
  /// one axis on the edge of the plot.
  void _paintFading(
    Canvas canvas,
    Coord coord,
    Rect plotArea,
    void Function(
      List<({Cartesian cartesian, double weight})> byWeight,
      _Place place,
    ) paint,
  ) {
    final shown = findCoords<Cartesian>(coord);
    final visibility = shown.fold(0.0, (sum, shown) => sum + shown.opacity);
    if (visibility == 0) return;
    final fading = visibility < 1;
    final byWeight = [
      for (final (coord: cartesian, :opacity) in shown)
        (cartesian: cartesian, weight: opacity / visibility),
    ]..sort((a, b) => b.weight.compareTo(a.weight));
    final place = !fading && shown.length > 1
        ? _placeBetweenScales(byWeight, plotArea)
        : _placeThrough(
            [for (final (:cartesian, weight: _) in byWeight) cartesian],
            coord,
            plotArea,
          );
    if (place == null) return;

    if (fading) {
      canvas.saveLayer(
        null,
        Paint()..color = Color.fromRGBO(0, 0, 0, visibility),
      );
    }
    paint(byWeight, place);
    if (fading) canvas.restore();
  }

  static Paint get _linePaint => Paint()
    ..color = axisColor
    ..strokeWidth = 1
    ..style = PaintingStyle.stroke;

  /// Draws the ticks, labels, title and grid of the axis at [place]: the
  /// ticks of every Cartesian [byWeight] move with the data, and their
  /// labels share the room, those of the Cartesian with the most weight
  /// first. As a new scale takes over, its labels take the place of the old
  /// ones.
  void _paint(
    Canvas canvas,
    List<({Cartesian cartesian, double weight})> byWeight,
    _Place place,
    Rect plotArea,
  ) {
    final labelCanvas = LabelCanvas(canvas);

    // Away from the plot, across the axis: down for the bottom axis.
    Offset outwardAt(double alongValue, [Cartesian? owner]) =>
        directionBetween(
          place.pixel(alongValue, _nudge, owner),
          place.pixel(alongValue, 0, owner),
        ) ??
        _outward;

    final scales = [
      for (final (:cartesian, :weight) in byWeight)
        if (_ticksOf(cartesian) case final ticks)
          (
            cartesian: cartesian,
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
      for (final (cartesian: _, ticks: _, :labels, :weight) in scales) {
        final largest = _largest(labels);
        widest += weight * largest.widest;
        tallest += weight * largest.tallest;
      }
      final middle = place.along.denormalize(0.5);
      final anchor = place.pixel(middle, 0);
      final outward = outwardAt(middle);
      final alongAxis = directionBetween(
            anchor,
            place.pixel(place.along.denormalize(0.5 + _nudge), 0),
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

    for (final (:cartesian, :ticks, :labels, :weight) in scales) {
      final gridPaint = Paint()
        ..color = gridColor.withValues(alpha: weight)
        ..strokeWidth = 1
        ..style = PaintingStyle.stroke;

      for (var i = 0; i < ticks.length; i++) {
        final anchor = place.pixel(ticks[i], 0, cartesian);
        // Beyond the end of the axis, like a tick of a linear scale above the
        // top of the logarithmic one it is morphing into, or with no place.
        if (!plotArea.inflate(_onEdge).contains(anchor)) continue;
        if (grid) {
          canvas
            ..save()
            ..clipRect(plotArea.inflate(_onEdge))
            ..drawPath(place.gridLine(ticks[i], cartesian), gridPaint)
            ..restore();
        }
        final outward = outwardAt(ticks[i], cartesian);
        final painted = labelCanvas.paintBeside(
          labels[i],
          anchor + outward * (_tickLength + _labelGap),
          outward,
        );
        if (painted) {
          canvas.drawLine(anchor, anchor + outward * _tickLength, _linePaint);
        }
      }
      disposeLabels(labels);
    }
  }

  /// Where the axis lies through [coord]: on the edge of the first of
  /// [cartesians] whose edge can be placed in [coord]. During a morph from a
  /// linear scale to a logarithmic one, 0 has no place, and the axis lies
  /// along the edge of the logarithmic one. The ends of the axis and the
  /// opposite edge, where the grid ends, are the furthest of all: one scale
  /// may end before the plot does, the other one after.
  _Place? _placeThrough(
    List<Cartesian> cartesians,
    Coord coord,
    Rect plotArea,
  ) {
    Offset pixel(double alongValue, double acrossValue) {
      final (first, second) = _point(alongValue, acrossValue);
      return coord.project(first, second, plotArea);
    }

    bool placeable(double alongValue, double acrossValue) =>
        pixel(alongValue, acrossValue).isFinite;

    for (final candidate in cartesians) {
      final (along, across) = (_scale(candidate), _acrossScale(candidate));
      final at = _acrossAt(across, 0);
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
          if (_acrossAt(_acrossScale(cartesian), 1) case final far
              when placeable(middle, far))
            far,
      ];
      final atPixel = pixel(middle, at);
      double distanceTo(double far) => (pixel(middle, far) - atPixel).distance;
      final far = fars.reduce((a, b) => distanceTo(a) >= distanceTo(b) ? a : b);

      return (
        along: along,
        pixel: (alongValue, position, [_]) =>
            pixel(alongValue, _acrossAt(across, position)),
        gridLine: (alongValue, [_]) => projectLine(
              coord,
              plotArea,
              _point(alongValue, at),
              _point(alongValue, far),
            ),
        line: projectLine(
          coord,
          plotArea,
          _point(ends.first, at),
          _point(ends.last, at),
        ),
      );
    }
    return null;
  }

  /// Where the axis lies between Cartesians whose scales cannot be
  /// interpolated, [shown] blended by their weights like the marks are.
  ///
  /// Each Cartesian puts the axis on the edge of the plot, at the start of
  /// its own scale: the blend of where they put a point of the axis keeps it
  /// there. Not the blend of where they put one value: the start of a linear
  /// scale may be below 0, where a logarithmic one has no place, and the
  /// start of the logarithmic one well inside the linear one.
  ///
  /// A tick of one scale that another cannot place, like 0 on a log scale,
  /// stays where its own Cartesian, its owner, puts it: it fades in or out
  /// there with its scale, as a tick of the other scale moves onto it.
  _Place _placeBetweenScales(
    List<({Cartesian cartesian, double weight})> shown,
    Rect plotArea,
  ) {
    Offset placeIn(Cartesian cartesian, double alongValue, double position) {
      final (first, second) = _point(
        alongValue,
        _acrossAt(_acrossScale(cartesian), position),
      );
      return cartesian.project(first, second, plotArea);
    }

    Offset pixel(double alongValue, double position, [Cartesian? owner]) {
      var pixel = Offset.zero;
      for (final (:cartesian, :weight) in shown) {
        if (weight == 0) continue;
        pixel += placeIn(cartesian, alongValue, position) * weight;
      }
      return pixel.isFinite || owner == null
          ? pixel
          : placeIn(owner, alongValue, position);
    }

    final path = Path();
    switch (side) {
      case CartesianAxisSide.bottom:
        path
          ..moveTo(plotArea.left, plotArea.bottom)
          ..lineTo(plotArea.right, plotArea.bottom);
      case CartesianAxisSide.left:
        path
          ..moveTo(plotArea.left, plotArea.top)
          ..lineTo(plotArea.left, plotArea.bottom);
      case CartesianAxisSide.top:
        path
          ..moveTo(plotArea.left, plotArea.top)
          ..lineTo(plotArea.right, plotArea.top);
      case CartesianAxisSide.right:
        path
          ..moveTo(plotArea.right, plotArea.top)
          ..lineTo(plotArea.right, plotArea.bottom);
    }

    return (
      along: _scale(shown.first.cartesian),
      pixel: pixel,
      // Cartesians keep lines straight, and so does their blend.
      gridLine: (alongValue, [owner]) {
        final (start, end) = (
          pixel(alongValue, 0, owner),
          pixel(alongValue, 1, owner),
        );
        return Path()
          ..moveTo(start.dx, start.dy)
          ..lineTo(end.dx, end.dy);
      },
      line: path,
    );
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
        CartesianAxisSide.bottom || CartesianAxisSide.top => (
            alongValue,
            acrossValue
          ),
        CartesianAxisSide.left || CartesianAxisSide.right => (
            acrossValue,
            alongValue
          ),
      };

  /// The value across the axis at [position]: 0 on the axis, 1 at the
  /// opposite edge of the plot, whichever edge the axis is on.
  double _acrossAt(Scale across, double position) => across.denormalize(
        side == CartesianAxisSide.top || side == CartesianAxisSide.right
            ? 1 - position
            : position,
      );

  /// When the pixels say nothing, the directions in a [Cartesian].
  Offset get _outward => switch (side) {
        CartesianAxisSide.bottom => const Offset(0, 1),
        CartesianAxisSide.left => const Offset(-1, 0),
        CartesianAxisSide.top => const Offset(0, -1),
        CartesianAxisSide.right => const Offset(1, 0),
      };

  Offset get _alongAxis => switch (side) {
        CartesianAxisSide.bottom || CartesianAxisSide.top => const Offset(1, 0),
        CartesianAxisSide.left ||
        CartesianAxisSide.right =>
          const Offset(0, -1),
      };

  Scale _acrossScale(Cartesian cartesian) => switch (side) {
        CartesianAxisSide.bottom || CartesianAxisSide.top => cartesian.y,
        CartesianAxisSide.left || CartesianAxisSide.right => cartesian.x,
      };

  List<double> _ticksOf(Cartesian cartesian) =>
      tickValues ?? _scale(cartesian).ticks(tickCount);

  Scale _scale(Cartesian cartesian) => switch (side) {
        CartesianAxisSide.bottom || CartesianAxisSide.top => cartesian.x,
        CartesianAxisSide.left || CartesianAxisSide.right => cartesian.y,
      };

  List<TextPainter> _layoutLabels(Cartesian cartesian, [List<double>? ticks]) {
    final scale = _scale(cartesian);
    return layoutLabels(ticks ?? _ticksOf(cartesian), scale, formatLabel);
  }

  TextPainter? _layoutTitle() =>
      title == null ? null : layoutText(title!, axisTitleStyle);

  static ({double widest, double tallest}) _largest(List<TextPainter> labels) =>
      (
        widest: labels.fold(0.0, (width, l) => math.max(width, l.width)),
        tallest: labels.fold(0.0, (height, l) => math.max(height, l.height)),
      );
}

/// Where a [CartesianAxis] lies on screen. [pixel] places a point of it:
/// [along] the axis, and across it as a position between 0 (on the axis)
/// and 1 (the opposite edge of the plot). [gridLine] goes across the plot
/// from a value along the axis, [line] is the axis itself. Given the
/// Cartesian whose tick the value is, they place it even where the coord
/// cannot.
typedef _Place = ({
  Scale along,
  Offset Function(double alongValue, double position, [Cartesian? owner]) pixel,
  Path Function(double alongValue, [Cartesian? owner]) gridLine,
  Path line,
});
