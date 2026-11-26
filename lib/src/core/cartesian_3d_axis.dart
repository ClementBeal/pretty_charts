import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'axis_labels.dart';
import 'cartesian_3d.dart';
import 'core.dart';

/// The box of a [Cartesian3D]: the three walls behind the data, with a grid
/// at the ticks of the scales, and the x, y and z axes along their edges,
/// with ticks, labels and titles.
///
/// As the camera turns, the walls behind the data change, and the axes move
/// to the edges on the outside of the box: the x and y axes along the floor,
/// in front, the z axis on the left side.
///
/// In another coord it draws nothing and needs no room. While the chart
/// morphs between a `Cartesian` and a [Cartesian3D], it tilts with the box
/// as it fades in or out.
///
/// ```dart
/// Chart(
///   coord: Cartesian3D(x: ..., y: ..., z: ...),
///   axes: [Cartesian3DAxis(xTitle: 'Longitude', yTitle: 'Latitude',
///       zTitle: 'Altitude (m)')],
///   layers: [...],
/// )
/// ```
final class Cartesian3DAxis extends ChartAxis {
  const Cartesian3DAxis({
    this.tickCount = 5,
    this.xTitle,
    this.yTitle,
    this.zTitle,
    this.formatX,
    this.formatY,
    this.formatZ,
    this.walls = true,
    this.grid = true,
  });

  /// Approximate number of ticks on each axis: the scales pick round values
  /// near it.
  final int tickCount;

  /// Written along each axis, after its labels.
  final String? xTitle;
  final String? yTitle;
  final String? zTitle;

  /// Write the labels of each axis; by default, its scale does.
  final TickFormat? formatX;
  final TickFormat? formatY;
  final TickFormat? formatZ;

  /// Whether the walls behind the data are filled.
  final bool walls;

  /// Whether to draw lines across the walls at each tick.
  final bool grid;

  static const _tickLength = 5.0;
  static const _labelGap = 3.0;
  static const _titleGap = 6.0;

  static const _wallColor = Color(0xFFF5F5F5);
  static const _edgeColor = Color(0xFFBDBDBD);

  @override
  EdgeInsets measure(Coord coord) {
    final shown = findCoords<Cartesian3D>(coord);
    if (shown.isEmpty) return EdgeInsets.zero;
    final cartesian3D = shown.first.coord;
    var (widest, tallest) = (0.0, 0.0);
    for (final axis in _Axis.values) {
      final labels = _layoutLabels(cartesian3D, axis);
      for (final label in labels) {
        widest = math.max(widest, label.width);
        tallest = math.max(tallest, label.height);
      }
      disposeLabels(labels);
    }
    var titleRoom = 0.0;
    for (final axis in _Axis.values) {
      final title = _layoutTitle(axis);
      if (title == null) continue;
      titleRoom = math.max(titleRoom, _titleGap + title.height);
      title.dispose();
    }
    // The axes go along the edges of the box, which may lie anywhere around
    // it as the camera turns: the same room on every side.
    final across = _tickLength + _labelGap + titleRoom;
    return EdgeInsets.symmetric(
      horizontal: across + widest,
      vertical: across + tallest,
    );
  }

  @override
  void paint(Canvas canvas, Coord coord, Rect plotArea) {
    if (coord is! Coord3D) return;
    final shown = findCoords<Cartesian3D>(coord);
    final visibility = shown.fold(0.0, (sum, shown) => sum + shown.opacity);
    if (visibility <= 0) return;
    // Between two boxes, the ticks of the one most shown.
    final cartesian3D =
        shown.reduce((a, b) => a.opacity >= b.opacity ? a : b).coord;
    final fading = visibility < 1;
    if (fading) {
      canvas.saveLayer(
        null,
        Paint()..color = Color.fromRGBO(0, 0, 0, visibility.clamp(0, 1)),
      );
    }
    _Box(this, cartesian3D, coord, plotArea).paint(canvas);
    if (fading) canvas.restore();
  }

  List<TextPainter> _layoutLabels(
    Cartesian3D cartesian3D,
    _Axis axis, [
    List<double>? ticks,
  ]) {
    final scale = axis.scaleOf(cartesian3D);
    return layoutLabels(
      ticks ?? scale.ticks(tickCount),
      scale,
      switch (axis) {
        _Axis.x => formatX,
        _Axis.y => formatY,
        _Axis.z => formatZ,
      },
    );
  }

  TextPainter? _layoutTitle(_Axis axis) => switch (switch (axis) {
        _Axis.x => xTitle,
        _Axis.y => yTitle,
        _Axis.z => zTitle,
      }) {
        final title? => layoutText(title, axisTitleStyle),
        null => null,
      };
}

enum _Axis {
  x,
  y,
  z;

  Scale scaleOf(Cartesian3D cartesian3D) => switch (this) {
        _Axis.x => cartesian3D.x,
        _Axis.y => cartesian3D.y,
        _Axis.z => cartesian3D.z,
      };
}

/// The box of [cartesian3D] as [coord] shows it, to paint its walls and
/// axes.
///
/// A point of the box is given by its position along each axis, from 0 (the
/// start of the scale) to 1 (its end).
final class _Box {
  _Box(this.axis, this.cartesian3D, this.coord, this.plotArea) {
    for (final axis in _Axis.values) {
      // The side of the box farther from the camera along that axis: the
      // floor, seen from above.
      final (start, end) = (
        _depthOfWall(axis, 0),
        _depthOfWall(axis, 1),
      );
      _backSides[axis.index] = end > start ? 1 : 0;
    }
  }

  final Cartesian3DAxis axis;
  final Cartesian3D cartesian3D;
  final Coord3D coord;
  final Rect plotArea;

  /// Along each axis, the position of the wall behind: 0 or 1.
  final _backSides = [0.0, 0.0, 0.0];

  double _backSide(_Axis axis) => _backSides[axis.index];

  double _frontSide(_Axis axis) => 1 - _backSide(axis);

  /// Where the point at positions [x], [y] and [z] of the box is seen.
  ({Offset pixel, double depth}) _at(double x, double y, double z) =>
      coord.project3D(
        cartesian3D.x.denormalize(x),
        cartesian3D.y.denormalize(y),
        cartesian3D.z.denormalize(z),
        plotArea,
      );

  Offset _pixel(double x, double y, double z) => _at(x, y, z).pixel;

  /// The point at [along] on [axis], and at [others] on the two other axes,
  /// in their order.
  Offset _pixelOn(_Axis axis, double along, (double, double) others) {
    final (first, second) = others;
    return switch (axis) {
      _Axis.x => _pixel(along, first, second),
      _Axis.y => _pixel(first, along, second),
      _Axis.z => _pixel(first, second, along),
    };
  }

  /// The two other axes than [axis], in their order.
  static (_Axis, _Axis) _othersThan(_Axis axis) => switch (axis) {
        _Axis.x => (_Axis.y, _Axis.z),
        _Axis.y => (_Axis.x, _Axis.z),
        _Axis.z => (_Axis.x, _Axis.y),
      };

  double _depthOfWall(_Axis axis, double side) => switch (axis) {
        _Axis.x => _at(side, 0.5, 0.5).depth,
        _Axis.y => _at(0.5, side, 0.5).depth,
        _Axis.z => _at(0.5, 0.5, side).depth,
      };

  void paint(Canvas canvas) {
    final ticks = {
      for (final axis in _Axis.values)
        axis: axis.scaleOf(cartesian3D).ticks(this.axis.tickCount),
    };

    // The walls behind the data, with their grids.
    final wallPaint = Paint()..color = Cartesian3DAxis._wallColor;
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    final edgePaint = Paint()
      ..color = Cartesian3DAxis._edgeColor
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;
    for (final wall in _Axis.values) {
      final side = _backSide(wall);
      final (first, second) = _othersThan(wall);
      // Its corners, around it.
      final corners = [
        for (final (a, b) in const [
          (0.0, 0.0),
          (1.0, 0.0),
          (1.0, 1.0),
          (0.0, 1.0)
        ])
          _pixelOn(wall, side, (a, b)),
      ];
      if (!corners.every((corner) => corner.isFinite)) continue;
      final outline = Path()..addPolygon(corners, true);
      if (axis.walls) canvas.drawPath(outline, wallPaint);
      if (axis.grid) {
        // Across the wall at each tick of its two axes.
        for (final (along, across) in [(first, second), (second, first)]) {
          for (final tick in ticks[along]!) {
            final position = along.scaleOf(cartesian3D).normalize(tick);
            if (!(position >= 0 && position <= 1)) continue;
            final (from, to) = (
              _pixelOnWall(wall, side, along, position, across, 0),
              _pixelOnWall(wall, side, along, position, across, 1),
            );
            canvas.drawLine(from, to, gridPaint);
          }
        }
      }
      canvas.drawPath(outline, edgePaint);
    }

    final labelCanvas = LabelCanvas(canvas);
    final center = _pixel(0.5, 0.5, 0.5);
    for (final along in _Axis.values) {
      _paintAxis(canvas, labelCanvas, along, ticks[along]!, center);
    }
  }

  /// The point of the wall across [wall], at [side], at [position] along
  /// [along] and [acrossPosition] along [across].
  Offset _pixelOnWall(
    _Axis wall,
    double side,
    _Axis along,
    double position,
    _Axis across,
    double acrossPosition,
  ) {
    final positions = [0.0, 0.0, 0.0];
    positions[wall.index] = side;
    positions[along.index] = position;
    positions[across.index] = acrossPosition;
    return _pixel(positions[0], positions[1], positions[2]);
  }

  /// The edge of the box [along] lies on: on the outside of the box, where
  /// a wall behind meets a side in front. The x and y axes along the floor,
  /// or the ceiling when the box is seen from below; the z axis on the left.
  (double, double) _edgeOf(_Axis along) => switch (along) {
        _Axis.x => (_frontSide(_Axis.y), _backSide(_Axis.z)),
        _Axis.y => (_frontSide(_Axis.x), _backSide(_Axis.z)),
        _Axis.z => _leftmost([
            (_backSide(_Axis.x), _frontSide(_Axis.y)),
            (_frontSide(_Axis.x), _backSide(_Axis.y)),
          ]),
      };

  (double, double) _leftmost(List<(double, double)> edges) => edges.reduce(
        (a, b) => _pixelOn(_Axis.z, 0.5, a).dx <= _pixelOn(_Axis.z, 0.5, b).dx
            ? a
            : b,
      );

  void _paintAxis(
    Canvas canvas,
    LabelCanvas labelCanvas,
    _Axis along,
    List<double> ticks,
    Offset boxCenter,
  ) {
    final edge = _edgeOf(along);
    final (start, end) = (_pixelOn(along, 0, edge), _pixelOn(along, 1, edge));
    final direction = directionBetween(start, end);
    // Seen end on, as the z axis from above: nothing to write along.
    if (direction == null || (end - start).distance < 1) return;

    // Across the edge, away from the box.
    var outward = Offset(-direction.dy, direction.dx);
    final middle = (start + end) / 2;
    final fromCenter = middle - boxCenter;
    if (outward.dx * fromCenter.dx + outward.dy * fromCenter.dy < 0) {
      outward = -outward;
    }

    canvas.drawLine(start, end, _linePaint);

    final scale = along.scaleOf(cartesian3D);
    final labels = axis._layoutLabels(cartesian3D, along, ticks);
    var (widest, tallest) = (0.0, 0.0);
    for (var i = 0; i < ticks.length; i++) {
      final position = scale.normalize(ticks[i]);
      if (!(position >= -_onEdge && position <= 1 + _onEdge)) continue;
      final anchor = _pixelOn(along, position, edge);
      if (!anchor.isFinite) continue;
      final painted = labelCanvas.paintBeside(
        labels[i],
        anchor +
            outward * (Cartesian3DAxis._tickLength + Cartesian3DAxis._labelGap),
        outward,
      );
      if (painted) {
        canvas.drawLine(
          anchor,
          anchor + outward * Cartesian3DAxis._tickLength,
          _linePaint,
        );
        widest = math.max(widest, labels[i].width);
        tallest = math.max(tallest, labels[i].height);
      }
    }
    disposeLabels(labels);

    final title = axis._layoutTitle(along);
    if (title == null) return;
    // Beyond the labels, along the edge.
    final labelsDepth = outward.dx.abs() * widest + outward.dy.abs() * tallest;
    labelCanvas.paintRotated(
      title,
      middle +
          outward *
              (Cartesian3DAxis._tickLength +
                  Cartesian3DAxis._labelGap +
                  labelsDepth +
                  Cartesian3DAxis._titleGap +
                  title.height / 2),
      readableAngle(direction),
    );
    title.dispose();
  }

  /// A tick at the end of a scale may be a hair beyond it.
  static const _onEdge = 1e-9;

  static final _linePaint = Paint()
    ..color = axisColor
    ..strokeWidth = 1
    ..style = PaintingStyle.stroke;
}
