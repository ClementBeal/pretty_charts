import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';

/// The move from the marks on screen to new marks.
///
/// Marks are paired by key once, when the transition is created; [at] then
/// only interpolates numbers:
/// - an old and a new mark with the same key move from one to the other. Two
///   lines with different numbers of points too: the one with fewer points
///   first gets extra points along its segments;
/// - when they cannot move into each other (points or bars whose number
///   changed, a line that became points…), the old one fades out while the new one fades
///   in;
/// - a new mark without an old one fades in, an old mark without a new one
///   fades out.
final class MarksTransition {
  MarksTransition(List<Mark> from, List<Mark> to)
      : _to = to,
        _steps = _plan(from, to);

  /// No transition: [marks] are shown as they are.
  MarksTransition.none(List<Mark> marks)
      : _to = marks,
        _steps = [for (final mark in marks) (mark, mark)];

  final List<Mark> _to;

  /// Each mark drawn during the transition, as its start and end states.
  final List<(Mark, Mark)> _steps;

  static List<(Mark, Mark)> _plan(List<Mark> from, List<Mark> to) {
    final keysToKeep = {for (final mark in to) mark.key};
    final fromByKey = {for (final mark in from) mark.key: mark};
    return [
      // Removed marks first, so that they fade out under the others.
      for (final mark in from)
        if (!keysToKeep.contains(mark.key)) (mark, _transparent(mark)),
      for (final mark in to) ..._pair(fromByKey[mark.key], mark),
    ];
  }

  static List<(Mark, Mark)> _pair(Mark? from, Mark to) => switch ((from, to)) {
        (null, _) => [(_transparent(to), to)],
        (final PathMark start, final PathMark end)
            when start.points.length != end.points.length &&
                start.points.isNotEmpty &&
                end.points.isNotEmpty =>
          [_alignLines(start, end)],
        (final Mark start, _) when canLerpMarks(start, to) => [(start, to)],
        (final Mark start, _) => [
            (start, _transparent(start)),
            (_transparent(to), to),
          ],
      };

  static (PathMark, PathMark) _alignLines(PathMark start, PathMark end) {
    final pointCount = math.max(start.points.length, end.points.length) ~/ 2;
    return (
      _copyPath(start, points: densify(start.points, pointCount)),
      _copyPath(end, points: densify(end.points, pointCount)),
    );
  }

  /// The same mark, fully transparent: where a fade in starts and a fade out
  /// ends.
  static Mark _transparent(Mark mark) => switch (mark) {
        PathMark() => _copyPath(mark, color: mark.color.withValues(alpha: 0)),
        PointsMark() => PointsMark(
            key: mark.key,
            positions: mark.positions,
            color: mark.color.withValues(alpha: 0),
            radius: mark.radius,
          ),
        RectsMark() => RectsMark(
            key: mark.key,
            corners: mark.corners,
            color: mark.color.withValues(alpha: 0),
          ),
      };

  static PathMark _copyPath(PathMark mark,
          {Float64List? points, Color? color}) =>
      PathMark(
        key: mark.key,
        points: points ?? mark.points,
        color: color ?? mark.color,
        strokeWidth: mark.strokeWidth,
      );

  /// The marks at [progress], from 0 (old marks) to 1 (new marks).
  List<Mark> at(double progress) {
    if (progress >= 1) return _to;
    return [
      for (final (start, end) in _steps)
        identical(start, end) ? end : lerpMark(start, end, progress),
    ];
  }
}

/// Whether [lerpMark] can move [from] into [to]: same type, same number of
/// points.
bool canLerpMarks(Mark from, Mark to) => switch ((from, to)) {
      (final PointsMark start, final PointsMark end) =>
        start.positions.length == end.positions.length,
      (final RectsMark start, final RectsMark end) =>
        start.corners.length == end.corners.length,
      (final PathMark start, final PathMark end) =>
        start.points.length == end.points.length,
      _ => false,
    };

/// The mark between [from] (progress 0) and [to] (progress 1).
///
/// When [canLerpMarks] is false, the result is [to]: the change is immediate.
Mark lerpMark(Mark from, Mark to, double progress) {
  if (!canLerpMarks(from, to)) return to;
  return switch ((from, to)) {
    (final PointsMark start, final PointsMark end) => PointsMark(
        key: end.key,
        positions: _lerpCoordinates(start.positions, end.positions, progress),
        color: Color.lerp(start.color, end.color, progress)!,
        radius: lerpDouble(start.radius, end.radius, progress)!,
      ),
    (final PathMark start, final PathMark end) => PathMark(
        key: end.key,
        points: _lerpCoordinates(start.points, end.points, progress),
        color: Color.lerp(start.color, end.color, progress)!,
        strokeWidth: lerpDouble(start.strokeWidth, end.strokeWidth, progress)!,
      ),
    (final RectsMark start, final RectsMark end) => RectsMark(
        key: end.key,
        corners: _lerpCoordinates(start.corners, end.corners, progress),
        color: Color.lerp(start.color, end.color, progress)!,
      ),
    _ => to,
  };
}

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
