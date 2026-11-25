import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';

/// The move from the marks on screen to new marks.
///
/// Marks are paired by key once, when the transition is created; [at] then
/// only interpolates numbers.
final class MarksTransition {
  /// Old and new marks with the same key are interpolated. A new mark without
  /// an old one appears directly; an old mark without a new one disappears
  /// directly.
  ///
  /// Two lines with different numbers of points are interpolated too: the one
  /// with fewer points first gets extra points along its segments.
  MarksTransition(List<Mark> from, List<Mark> to)
      : _to = to,
        _pairs = _pairByKey(from, to);

  /// No transition: [marks] are shown as they are.
  MarksTransition.none(List<Mark> marks)
      : _to = marks,
        _pairs = [for (final mark in marks) (null, mark)];

  final List<Mark> _to;

  /// Each new mark with the old mark it starts from, if any.
  final List<(Mark?, Mark)> _pairs;

  static List<(Mark?, Mark)> _pairByKey(List<Mark> from, List<Mark> to) {
    final fromByKey = {for (final mark in from) mark.key: mark};
    return [for (final mark in to) _align(fromByKey[mark.key], mark)];
  }

  /// Makes [from] and [to] interpolable when they are not yet.
  static (Mark?, Mark) _align(Mark? from, Mark to) => switch ((from, to)) {
        (final PathMark start, final PathMark end)
            when start.points.length != end.points.length &&
                start.points.isNotEmpty &&
                end.points.isNotEmpty =>
          _alignLines(start, end),
        _ => (from, to),
      };

  static (PathMark, PathMark) _alignLines(PathMark start, PathMark end) {
    final pointCount = math.max(start.points.length, end.points.length) ~/ 2;
    return (
      _withPoints(start, densify(start.points, pointCount)),
      _withPoints(end, densify(end.points, pointCount)),
    );
  }

  static PathMark _withPoints(PathMark mark, Float64List points) => PathMark(
        key: mark.key,
        points: points,
        color: mark.color,
        strokeWidth: mark.strokeWidth,
      );

  /// The marks at [progress], from 0 (old marks) to 1 (new marks).
  List<Mark> at(double progress) {
    if (progress >= 1) return _to;
    return [
      for (final (from, to) in _pairs)
        from == null ? to : lerpMark(from, to, progress),
    ];
  }
}

/// The mark between [from] (progress 0) and [to] (progress 1).
///
/// Only marks of the same type with the same number of points can be
/// interpolated. For any other pair, the result is [to]: the change is
/// immediate.
Mark lerpMark(Mark from, Mark to, double progress) => switch ((from, to)) {
      (final PointsMark start, final PointsMark end)
          when start.positions.length == end.positions.length =>
        PointsMark(
          key: end.key,
          positions: _lerpCoordinates(start.positions, end.positions, progress),
          color: Color.lerp(start.color, end.color, progress)!,
          radius: lerpDouble(start.radius, end.radius, progress)!,
        ),
      (final PathMark start, final PathMark end)
          when start.points.length == end.points.length =>
        PathMark(
          key: end.key,
          points: _lerpCoordinates(start.points, end.points, progress),
          color: Color.lerp(start.color, end.color, progress)!,
          strokeWidth:
              lerpDouble(start.strokeWidth, end.strokeWidth, progress)!,
        ),
      _ => to,
    };

Float64List _lerpCoordinates(
  Float64List start,
  Float64List end,
  double progress,
) {
  final coordinates = Float64List(end.length);
  for (var i = 0; i < end.length; i++) {
    coordinates[i] = start[i] + (end[i] - start[i]) * progress;
  }
  return coordinates;
}

/// Adds points along a polyline ([points] is `x0, y0, x1, y1, …`) until it has
/// [pointCount] points, without changing its shape.
///
/// Every original point is kept, and the new ones are spread evenly over the
/// segments: a line drawn through the result looks exactly the same. This is
/// what lets a line of 2 points morph into a line of 61: at the start of the
/// transition, 59 of the 61 points sit on the 2-point line.
Float64List densify(Float64List points, int pointCount) {
  final originalCount = points.length ~/ 2;
  assert(
    pointCount >= originalCount,
    'Cannot densify $originalCount points into $pointCount',
  );
  if (pointCount == originalCount) return points;

  final densified = Float64List(pointCount * 2);
  var written = 0;
  void add(double x, double y) {
    densified[written++] = x;
    densified[written++] = y;
  }

  // A single point has no segment to put new points on: repeat it.
  if (originalCount == 1) {
    for (var i = 0; i < pointCount; i++) {
      add(points[0], points[1]);
    }
    return densified;
  }

  final segmentCount = originalCount - 1;
  final extraCount = pointCount - originalCount;
  for (var segment = 0; segment < segmentCount; segment++) {
    final (startX, startY) = (points[segment * 2], points[segment * 2 + 1]);
    final (endX, endY) = (points[segment * 2 + 2], points[segment * 2 + 3]);
    // The first `extraCount % segmentCount` segments take one more point, so
    // that the extra points add up to exactly extraCount.
    final extraInSegment = extraCount ~/ segmentCount +
        (segment < extraCount % segmentCount ? 1 : 0);

    add(startX, startY);
    for (var i = 1; i <= extraInSegment; i++) {
      final fraction = i / (extraInSegment + 1);
      add(
        startX + (endX - startX) * fraction,
        startY + (endY - startY) * fraction,
      );
    }
  }
  add(points[points.length - 2], points[points.length - 1]);
  return densified;
}
