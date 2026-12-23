import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:flutter/painting.dart';

import 'axis_labels.dart';
import 'contours.dart';
import 'core.dart';
import 'mark_painting_3d.dart';

/// Draws [mark] through [coord].
///
/// A point that cannot be projected (a value of 0 on a log scale, NaN for
/// missing data) is left out: a line breaks around it.
void paintMark(Canvas canvas, Mark mark, Coord coord, Rect plotArea) {
  switch (mark) {
    case PathMark():
      _paintPath(canvas, mark, coord, plotArea);
    case PointsMark():
      _paintPoints(canvas, mark, coord, plotArea);
    case RectsMark():
      _paintRects(canvas, mark, coord, plotArea);
    case ShapesMark():
      _paintShapes(canvas, mark, coord, plotArea);
    case TextMark():
      _paintTexts(canvas, mark, coord, plotArea);
    case ContourMark():
      _paintContours(canvas, mark, coord, plotArea);
    case Mark3D():
      paint3DMarks(canvas, [mark], coord, plotArea);
  }
}

/// The data item of [marks] closest to [position], within [maxDistance]
/// pixels of its edge, or null. Being inside a bar or a point counts as a
/// distance of 0: inside several bubbles, the smallest wins, being on top.
/// Marks drawn last are on top, so they win a tie.
///
/// A polygon is a region under the data: it is hit only when [position] is
/// inside it and no point, line or bar is.
ChartHit? hitTestMarks(
  List<Mark> marks,
  Offset position,
  Coord coord,
  Rect plotArea, {
  required double maxDistance,
}) {
  ChartHit? closest;
  // The polygon on top under the position.
  ChartHit? region;
  var closestDistance = maxDistance;
  var closestRadius = double.infinity;
  for (final mark in marks.reversed) {
    switch (mark) {
      case PathMark(points: final coordinates) ||
            PointsMark(positions: final coordinates):
        for (var i = 0; i < coordinates.length; i += 2) {
          final (x, y) = (coordinates[i], coordinates[i + 1]);
          final radius = mark is PointsMark ? mark.radiusAt(i ~/ 2) : 0.0;
          final distance = math.max(
            0.0,
            (coord.project(x, y, plotArea) - position).distance - radius,
          );
          if (distance < closestDistance ||
              (distance == 0 &&
                  closestDistance == 0 &&
                  radius < closestRadius)) {
            closestDistance = distance;
            closestRadius = radius;
            closest = ChartHit(mark: mark, index: i ~/ 2, x: x, y: y);
          }
        }
      // See hitTest3DMarks: their depth decides.
      case TextMark() || Mark3D():
        continue;
      case ContourMark(:final bandColors?):
        if (region != null) continue;
        region = _hitContours(mark, bandColors, position, coord, plotArea);
      case ContourMark():
        continue;
      case ShapesMark(:final shapes):
        if (region != null) continue;
        for (final (i, shape) in shapes.indexed) {
          if (!_shapePath(shape, coord, plotArea).contains(position)) continue;
          final (x, y) = _centroid(shape);
          region = ChartHit(mark: mark, index: i, x: x, y: y);
          break;
        }
      case RectsMark(:final corners):
        for (var i = 0; i < corners.length; i += 4) {
          final path =
              _rectPath(corners, i, coord, plotArea, pull: mark.pullAt(i ~/ 4));
          if (path != null && path.contains(position)) {
            return ChartHit(
              mark: mark,
              index: i ~/ 4,
              x: (corners[i] + corners[i + 2]) / 2,
              y: corners[i + 3],
            );
          }
        }
    }
  }
  return closest ?? region;
}

/// The outline of [shape], closed.
Path _shapePath(Float64List shape, Coord coord, Rect plotArea) {
  final path = _GappedPath(coord, plotArea);
  if (shape.isEmpty) return path.path;
  path.moveTo(shape[0], shape[1]);
  for (var i = 2; i < shape.length; i += 2) {
    path.segment(shape[i - 2], shape[i - 1], shape[i], shape[i + 1]);
  }
  path.segment(
    shape[shape.length - 2],
    shape[shape.length - 1],
    shape[0],
    shape[1],
  );
  return path.path..close();
}

/// The middle of the area of [shape], in data coordinates; the average of
/// its points when it has no area.
(double, double) _centroid(Float64List shape) {
  final count = shape.length ~/ 2;
  var (area, x, y) = (0.0, 0.0, 0.0);
  for (var i = 0; i < count; i++) {
    final j = (i + 1) % count;
    final (x0, y0) = (shape[i * 2], shape[i * 2 + 1]);
    final (x1, y1) = (shape[j * 2], shape[j * 2 + 1]);
    final cross = x0 * y1 - x1 * y0;
    area += cross;
    x += (x0 + x1) * cross;
    y += (y0 + y1) * cross;
  }
  if (area.abs() > 1e-12) return (x / (3 * area), y / (3 * area));
  var (sumX, sumY) = (0.0, 0.0);
  for (var i = 0; i < count; i++) {
    sumX += shape[i * 2];
    sumY += shape[i * 2 + 1];
  }
  return (sumX / count, sumY / count);
}

/// Shows which item [hit] is: a ring around a point, an outline around a bar
/// or a polygon.
void paintHighlight(Canvas canvas, ChartHit hit, Coord coord, Rect plotArea) {
  final stroke = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.5;
  switch (hit.mark) {
    // A bubble: an outline around it, darker than it, like around a bar.
    case final PointsMark points
        when points.radiusAt(hit.index) >= _highlightRadius:
      final center = coord.project(hit.x, hit.y, plotArea);
      if (!center.isFinite) return;
      canvas.drawCircle(
        center,
        points.radiusAt(hit.index),
        stroke..color = Color.lerp(points.color, _black, 0.4)!,
      );
    case PathMark(:final color) || PointsMark(:final color):
      final center = coord.project(hit.x, hit.y, plotArea);
      if (!center.isFinite) return;
      canvas
        ..drawCircle(center, _highlightRadius, Paint()..color = _white)
        ..drawCircle(center, _highlightRadius, stroke..color = color);
    case TextMark():
      return;
    // A ring around the point, of a scatter, a line or a surface.
    case Mark3D():
      final z = hit.z;
      if (z == null) return;
      final center = project3DPoint(coord, hit.x, hit.y, z, plotArea).pixel;
      if (!center.isFinite) return;
      canvas
        ..drawCircle(center, _highlightRadius, Paint()..color = _white)
        ..drawCircle(center, _highlightRadius, stroke..color = hit.color);
    // The lines around the region.
    case final ContourMark contour:
      final lines = contoursOf(contour).lines;
      for (final level in [hit.index - 1, hit.index]) {
        if (level < 0 || level >= lines.length) continue;
        _paintPath(
          canvas,
          PathMark(
            key: contour.key,
            points: lines[level],
            color: Color.lerp(hit.color, _black, 0.4)!,
            strokeWidth: 2.5,
          ),
          coord,
          plotArea,
        );
      }
    case ShapesMark(:final shapes):
      if (hit.index >= shapes.length) return;
      canvas.drawPath(
        _shapePath(shapes[hit.index], coord, plotArea),
        stroke..color = Color.lerp(hit.color, _black, 0.4)!,
      );
    case RectsMark(:final corners):
      final path = _rectPath(
        corners,
        hit.index * 4,
        coord,
        plotArea,
        pull: (hit.mark as RectsMark).pullAt(hit.index),
      );
      if (path == null) return;
      // Darker than the bar, to stand out on it.
      canvas.drawPath(
        path,
        stroke..color = Color.lerp(hit.color, _black, 0.4)!,
      );
  }
}

const _highlightRadius = 6.0;
const _white = Color(0xFFFFFFFF);
const _black = Color(0xFF000000);

/// Enough for a segment going all around a polar chart to look round.
const _maxPiecesPerSegment = 32;

/// How far, in pixels, a straight piece may be from the curve it stands for:
/// a quarter of a pixel cannot be seen.
const _maxDeviation = 0.25;

void _paintPath(Canvas canvas, PathMark mark, Coord coord, Rect plotArea) {
  final points = mark.points;
  // A line needs at least two points.
  if (points.length < 4) return;

  final path = _GappedPath(coord, plotArea)..moveTo(points[0], points[1]);
  for (var i = 2; i < points.length; i += 2) {
    path.segment(points[i - 2], points[i - 1], points[i], points[i + 1]);
  }

  canvas.drawPath(
    switch (mark.dash) {
      final dash? => _dashed(path.path, dash),
      null => path.path,
    },
    Paint()
      ..style = PaintingStyle.stroke
      ..color = mark.color
      ..strokeWidth = mark.strokeWidth
      ..strokeJoin = StrokeJoin.round,
  );
}

/// [path] cut into dashes: [pattern] holds the length of a dash, then of
/// the gap after it, and so on, starting over at each end.
Path _dashed(Path path, List<double> pattern) {
  final dashed = Path();
  if (pattern.isEmpty || pattern.any((length) => !(length > 0))) return path;
  for (final contour in path.computeMetrics()) {
    var distance = 0.0;
    for (var i = 0; distance < contour.length; i++) {
      final length = pattern[i % pattern.length];
      if (i.isEven) {
        dashed.addPath(
          contour.extractPath(distance, distance + length),
          Offset.zero,
        );
      }
      distance += length;
    }
  }
  return dashed;
}

/// All the rectangles of [mark] of the same color as one path, in a single
/// draw call per color.
void _paintRects(Canvas canvas, RectsMark mark, Coord coord, Rect plotArea) {
  final paths = <Color, Path>{};
  final borders = Path();
  for (var i = 0; i < mark.corners.length; i += 4) {
    final rect = _rectPath(
      mark.corners,
      i,
      coord,
      plotArea,
      pull: mark.pullAt(i ~/ 4),
    );
    if (rect == null) continue;
    paths
        .putIfAbsent(mark.colorAt(i ~/ 4), Path.new)
        .addPath(rect, Offset.zero);
    if (mark.borderWidth > 0) borders.addPath(rect, Offset.zero);
  }
  for (final MapEntry(key: color, value: path) in paths.entries) {
    canvas.drawPath(path, Paint()..color = color);
  }
  if (mark.borderWidth > 0) {
    canvas.drawPath(
      borders,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = mark.borderColor
        ..strokeWidth = mark.borderWidth,
    );
  }
}

/// The outline of the rectangle starting at [start] in [corners], or null
/// when one of its corners cannot be projected: it is not drawn. A [pull]
/// moves it that many pixels from the middle of its bottom side towards the
/// middle of its top side.
Path? _rectPath(
  Float64List corners,
  int start,
  Coord coord,
  Rect plotArea, {
  double pull = 0,
}) {
  final (left, bottom, right, top) = (
    corners[start],
    corners[start + 1],
    corners[start + 2],
    corners[start + 3],
  );
  for (final (x, y) in [
    (left, bottom),
    (right, bottom),
    (right, top),
    (left, top),
  ]) {
    if (!coord.project(x, y, plotArea).isFinite) return null;
  }

  // Around the rectangle, edge by edge: each one may bend.
  final path = _GappedPath(coord, plotArea)
    ..moveTo(left, bottom)
    ..segment(left, bottom, right, bottom)
    ..segment(right, bottom, right, top)
    ..segment(right, top, left, top)
    ..segment(left, top, left, bottom);
  path.path.close();
  if (pull == 0) return path.path;
  final middle = (left + right) / 2;
  final direction = directionBetween(
    coord.project(middle, bottom, plotArea),
    coord.project(middle, top, plotArea),
  );
  return direction == null ? path.path : path.path.shift(direction * pull);
}

/// All the shapes of [mark] as one filled path per color and one outline per
/// color and width, in as few draw calls: where shapes overlap, as bars
/// splitting apart, they look like one.
void _paintShapes(Canvas canvas, ShapesMark mark, Coord coord, Rect plotArea) {
  final fills = <Color, _GappedPath>{};
  final outlines = <(Color, double), _GappedPath>{};
  for (final (i, shape) in mark.shapes.indexed) {
    if (shape.isEmpty) continue;
    final (color, width) = (mark.colorAt(i), mark.strokeWidths[i]);
    final fill = fills.putIfAbsent(color, () => _GappedPath(coord, plotArea));
    for (final path in [
      fill,
      if (width > 0)
        outlines.putIfAbsent(
          (color, width),
          () => _GappedPath(coord, plotArea),
        ),
    ]) {
      path.moveTo(shape[0], shape[1]);
      for (var i = 2; i < shape.length; i += 2) {
        path.segment(shape[i - 2], shape[i - 1], shape[i], shape[i + 1]);
      }
      path.segment(
        shape[shape.length - 2],
        shape[shape.length - 1],
        shape[0],
        shape[1],
      );
    }
    // Not the outline: a closed outline has no ends, and a shape shrunk to a
    // point would draw nothing instead of a round dot.
    fill.path.close();
  }

  for (final MapEntry(key: color, value: fill) in fills.entries) {
    canvas.drawPath(fill.path, Paint()..color = color);
  }
  for (final MapEntry(key: (color, width), value: outline)
      in outlines.entries) {
    canvas.drawPath(
      outline.path,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = color
        ..strokeWidth = width
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
  }
}

/// The regions of [mark], each band in its color, then the lines over them.
void _paintContours(
  Canvas canvas,
  ContourMark mark,
  Coord coord,
  Rect plotArea,
) {
  final contours = contoursOf(mark);
  final opacity = mark.opacity.clamp(0.0, 1.0);
  Color shown(Color color) => color.withValues(alpha: color.a * opacity);
  if (mark.bandColors case final colors?) {
    for (final (band, shapes) in contours.bands.indexed) {
      if (shapes.isEmpty) continue;
      _paintShapes(
        canvas,
        ShapesMark(
          key: mark.key,
          shapes: shapes,
          color: shown(colors[band]),
          strokeWidths: Float64List(shapes.length),
        ),
        coord,
        plotArea,
      );
    }
  }
  if (mark.lineColors case final colors? when mark.lineWidth > 0) {
    for (final (level, line) in contours.lines.indexed) {
      _paintPath(
        canvas,
        PathMark(
          key: mark.key,
          points: line,
          color: shown(colors[level]),
          strokeWidth: mark.lineWidth,
        ),
        coord,
        plotArea,
      );
    }
  }
}

/// The region of [mark] at [position], its band as index, in the middle of
/// the cell under [position]; or null.
ChartHit? _hitContours(
  ContourMark mark,
  List<Color> bandColors,
  Offset position,
  Coord coord,
  Rect plotArea,
) {
  final contours = contoursOf(mark);
  final cellWidth = (mark.x.max - mark.x.min) / (mark.columns - 1);
  for (final (band, shapes) in contours.bands.indexed) {
    for (final shape in shapes) {
      if (!_shapePath(shape, coord, plotArea).contains(position)) continue;
      // Cells side by side in a region are one rectangle: the cell under
      // the pointer, rather than the middle of a long row.
      if (shape.length == 8 && shape[4] - shape[0] > cellWidth * 1.5) {
        final (left, bottom, top) = (shape[0], shape[1], shape[5]);
        final cells = ((shape[4] - left) / cellWidth).round();
        for (var i = 0; i < cells; i++) {
          final cell = Float64List.fromList([
            left + i * cellWidth,
            bottom,
            left + (i + 1) * cellWidth,
            bottom,
            left + (i + 1) * cellWidth,
            top,
            left + i * cellWidth,
            top,
          ]);
          if (_shapePath(cell, coord, plotArea).contains(position)) {
            return ChartHit(
              mark: mark,
              index: band,
              x: left + (i + 0.5) * cellWidth,
              y: (bottom + top) / 2,
            );
          }
        }
      }
      final (x, y) = _centroid(shape);
      return ChartHit(mark: mark, index: band, x: x, y: y);
    }
  }
  return null;
}

/// Each text centered on its position, unless it would cover a text already
/// written: where texts crowd, some are left out rather than unreadable.
void _paintTexts(Canvas canvas, TextMark mark, Coord coord, Rect plotArea) {
  final labelCanvas = LabelCanvas(canvas);
  for (var i = 0; i < mark.texts.length; i++) {
    final fontSize = mark.fontSizeAt(i);
    // Too small to read: a text growing from nothing, or shrinking to it.
    if (fontSize < _smallestFontSize) continue;
    final center = coord.project(
      mark.positions[i * 2],
      mark.positions[i * 2 + 1],
      plotArea,
    );
    if (!center.isFinite) continue;
    final text = layoutText(
      mark.texts[i],
      TextStyle(color: mark.color, fontSize: fontSize),
    );
    var middle = center + mark.offset;
    if (!mark.outward) {
      middle += switch (mark.anchor) {
        TextAnchor.center => Offset.zero,
        TextAnchor.start => Offset(text.width / 2 + _outwardGap, 0),
        TextAnchor.end => Offset(-text.width / 2 - _outwardGap, 0),
      };
    }
    if (mark.outward) {
      final direction = _outwardAt(
        mark.positions[i * 2],
        mark.positions[i * 2 + 1],
        coord,
        plotArea,
      );
      // The side of the text facing its position just beyond it.
      if (direction != null) {
        middle += direction *
            (direction.dx.abs() * text.width / 2 +
                direction.dy.abs() * text.height / 2 +
                _outwardGap);
      }
    }
    final box = middle - Offset(text.width / 2, text.height / 2) & text.size;
    if (mark.keepAll) {
      text.paint(canvas, box.topLeft);
    } else if (_fits(box, mark.bounds, i, coord, plotArea)) {
      labelCanvas.paintAt(text, box.topLeft);
    }
    text.dispose();
  }
}

const _smallestFontSize = 1.0;

/// Between a text written outward, or beside its position, and its
/// position, in pixels.
const _outwardGap = 4.0;

/// The direction on screen in which y grows at ([x], [y]), or null when
/// there is none.
Offset? _outwardAt(double x, double y, Coord coord, Rect plotArea) {
  final step = math.max(y.abs(), 1) * 1e-3;
  return directionBetween(
    coord.project(x, y, plotArea),
    coord.project(x, y + step, plotArea),
  );
}

/// Whether [box] is inside the rectangle [index] of [bounds], drawn through
/// [coord]; always when there are no bounds.
bool _fits(
  Rect box,
  Float64List? bounds,
  int index,
  Coord coord,
  Rect plotArea,
) {
  if (bounds == null) return true;
  final room = _rectPath(bounds, index * 4, coord, plotArea);
  return room != null &&
      [box.topLeft, box.topRight, box.bottomLeft, box.bottomRight]
          .every(room.contains);
}

void _paintPoints(Canvas canvas, PointsMark mark, Coord coord, Rect plotArea) {
  if (mark.radii != null) return _paintBubbles(canvas, mark, coord, plotArea);
  if (mark.shape != PointShape.circle) {
    return _paintMarkers(canvas, mark, coord, plotArea);
  }
  final positions = mark.positions;
  final screenPositions = Float32List(positions.length);
  var written = 0;
  for (var i = 0; i < positions.length; i += 2) {
    final point = coord.project(positions[i], positions[i + 1], plotArea);
    if (!point.isFinite) continue;
    screenPositions[written++] = point.dx;
    screenPositions[written++] = point.dy;
  }

  // All the points in a single draw call: a round cap of width 2 × radius
  // draws each point as a disc.
  canvas.drawRawPoints(
    PointMode.points,
    written == screenPositions.length
        ? screenPositions
        : Float32List.sublistView(screenPositions, 0, written),
    Paint()
      ..color = mark.color
      ..strokeWidth = mark.radius * 2
      ..strokeCap = StrokeCap.round,
  );
}

/// Points drawn as crosses or square outlines, all in a single path.
void _paintMarkers(Canvas canvas, PointsMark mark, Coord coord, Rect plotArea) {
  final path = Path();
  final radius = mark.radius;
  for (var i = 0; i < mark.positions.length; i += 2) {
    final center =
        coord.project(mark.positions[i], mark.positions[i + 1], plotArea);
    if (!center.isFinite) continue;
    switch (mark.shape) {
      case PointShape.cross:
        path
          ..moveTo(center.dx - radius, center.dy)
          ..lineTo(center.dx + radius, center.dy)
          ..moveTo(center.dx, center.dy - radius)
          ..lineTo(center.dx, center.dy + radius);
      case PointShape.square:
        path.addRect(Rect.fromCircle(center: center, radius: radius));
      case PointShape.diamond:
        path
          ..moveTo(center.dx - radius, center.dy)
          ..lineTo(center.dx, center.dy - radius)
          ..lineTo(center.dx + radius, center.dy)
          ..lineTo(center.dx, center.dy + radius)
          ..close();
      case PointShape.circle:
        break;
    }
  }
  canvas.drawPath(
    path,
    Paint()
      ..style = mark.shape == PointShape.diamond
          ? PaintingStyle.fill
          : PaintingStyle.stroke
      ..color = mark.color
      ..strokeWidth = mark.shape == PointShape.cross ? 2 : 1.5,
  );
}

/// Points of different sizes, one disc each: the largest first, so that none
/// hides a smaller one.
void _paintBubbles(Canvas canvas, PointsMark mark, Coord coord, Rect plotArea) {
  final positions = mark.positions;
  final order = List.generate(positions.length ~/ 2, (i) => i)
    ..sort((a, b) => mark.radiusAt(b).compareTo(mark.radiusAt(a)));
  final paint = Paint()..color = mark.color;
  for (final i in order) {
    final center =
        coord.project(positions[i * 2], positions[i * 2 + 1], plotArea);
    if (center.isFinite) canvas.drawCircle(center, mark.radiusAt(i), paint);
  }
}

/// The line from [from] to [to], two data points, drawn through [coord]: what
/// axes draw their lines and grids with, so that they bend with the marks
/// during a morph. Straight in a Cartesian; a spoke, an arc or a whole circle
/// in a Polar.
Path projectLine(
  Coord coord,
  Rect plotArea,
  (double, double) from,
  (double, double) to,
) {
  // A whole circle bends more than a segment can follow: it is cut first.
  final segments = coord.preservesStraightLines ? 1 : _segmentsPerLine;
  final (fromX, fromY) = from;
  final (toX, toY) = to;
  final path = _GappedPath(coord, plotArea)..moveTo(fromX, fromY);
  var (x, y) = from;
  for (var segment = 1; segment <= segments; segment++) {
    final fraction = segment / segments;
    final (nextX, nextY) = (
      fromX + (toX - fromX) * fraction,
      fromY + (toY - fromY) * fraction,
    );
    path.segment(x, y, nextX, nextY);
    (x, y) = (nextX, nextY);
  }
  return path.path;
}

/// 8 × 32 pieces at most: a whole circle looks round at any size.
const _segmentsPerLine = 8;

/// A path through data points, projected by [coord]. It breaks where a point
/// cannot be projected, and starts again at the next one that can.
class _GappedPath {
  _GappedPath(this.coord, this.plotArea);

  final Coord coord;
  final Rect plotArea;
  final path = Path();

  /// The last point drawn, or null when it could not be projected: the next
  /// point starts a new piece of path.
  Offset? _lastPixel;

  void moveTo(double x, double y) {
    _lastPixel = null;
    _addPixel(coord.project(x, y, plotArea));
  }

  /// From ([fromX], [fromY]), where the path is, to ([toX], [toY]).
  ///
  /// In a coord that bends straight lines, the segment is cut into straight
  /// pieces that follow the coord: as few as possible, so that a line of
  /// 100,000 short segments stays 100,000 pieces.
  void segment(double fromX, double fromY, double toX, double toY) {
    final end = coord.project(toX, toY, plotArea);
    final start = _lastPixel;
    if (coord.preservesStraightLines || start == null || !end.isFinite) {
      _addPixel(end);
      return;
    }

    // How far the curve bulges from the straight line at its middle. A piece
    // n times shorter of the same curve bulges n² times less (like an arc),
    // so n pieces bulge deviation / n²: enough pieces to bring it under
    // _maxDeviation.
    final middle = coord.project(
      (fromX + toX) / 2,
      (fromY + toY) / 2,
      plotArea,
    );
    final deviation = middle.isFinite
        ? (middle - (start + end) / 2).distance
        : double.infinity;
    final pieces = deviation.isFinite
        ? math
            .sqrt(deviation / _maxDeviation)
            .ceil()
            .clamp(1, _maxPiecesPerSegment)
        : _maxPiecesPerSegment;

    for (var piece = 1; piece < pieces; piece++) {
      final fraction = piece / pieces;
      _addPixel(
        coord.project(
          fromX + (toX - fromX) * fraction,
          fromY + (toY - fromY) * fraction,
          plotArea,
        ),
      );
    }
    _addPixel(end);
  }

  void _addPixel(Offset pixel) {
    if (!pixel.isFinite) {
      _lastPixel = null;
    } else if (_lastPixel == null) {
      path.moveTo(pixel.dx, pixel.dy);
      _lastPixel = pixel;
    } else {
      path.lineTo(pixel.dx, pixel.dy);
      _lastPixel = pixel;
    }
  }
}
