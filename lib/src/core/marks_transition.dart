import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';
import 'mark_morph.dart';

/// The move from the marks on screen to new marks. Nothing fades: every mark
/// turns into another one, or into nothing.
///
/// Marks are paired once, when the transition is created; [at] then only
/// interpolates numbers:
/// - an old and a new mark with the same key, or from layers with the same
///   label (the same series, shown another way), turn into each other. Two
///   lines with different numbers of points move point by point, the one
///   with fewer points first getting extra points along its segments; a line
///   and bars, points whose number changed…, through shapes: see
///   [morphMarks];
/// - an old mark without a new one is absorbed by a new mark of the same
///   color, as points of measures by the bars that replace their line; with
///   none, it shrinks to nothing where it is. A new mark without an old one
///   comes out of an old mark of the same color, or grows from nothing.
final class MarksTransition {
  /// [seriesOf] gives the series of a mark from its key: the label of its
  /// layer.
  MarksTransition(
    List<Mark> from,
    List<Mark> to, {
    Map<Object, Object?> seriesOf = const {},
  })  : _to = to,
        _steps = _plan(from, to, seriesOf);

  /// No transition: [marks] are shown as they are.
  MarksTransition.none(List<Mark> marks)
      : _to = marks,
        _steps = [for (final mark in marks) (mark, mark)];

  final List<Mark> _to;

  /// Each mark drawn during the transition, as its start and end states.
  final List<(Mark, Mark)> _steps;

  static List<(Mark, Mark)> _plan(
    List<Mark> from,
    List<Mark> to,
    Map<Object, Object?> seriesOf,
  ) {
    final fromByKey = {for (final mark in from) mark.key: mark};
    final partners = <Mark, Mark>{
      for (final mark in to)
        if (fromByKey[mark.key] case final partner?) mark: partner,
    };
    // The same series, under another key: temperatures and rainfalls of a
    // city.
    for (final mark in to) {
      if (partners.containsKey(mark)) continue;
      final series = seriesOf[mark.key];
      if (series == null) continue;
      final paired = partners.values.toSet();
      final partner = from.where(
        (old) => !paired.contains(old) && seriesOf[old.key] == series,
      );
      if (partner.firstOrNull case final partner?) partners[mark] = partner;
    }
    final paired = partners.values.toSet();

    return [
      // Removed marks first, so that they go under the others.
      for (final mark in from)
        if (!paired.contains(mark))
          switch (_sameColor(mark, to)) {
            final into? => absorbMark(mark, into),
            null => collapseMark(mark),
          },
      for (final mark in to)
        switch (partners[mark]) {
          final partner? => _pair(partner, mark),
          null => _reversed(switch (_sameColor(mark, from)) {
              final source? => absorbMark(mark, source),
              null => collapseMark(mark),
            }),
        },
    ];
  }

  static (Mark, Mark) _pair(Mark from, Mark to) => switch ((from, to)) {
        (final PathMark start, final PathMark end)
            when start.points.length != end.points.length &&
                start.points.isNotEmpty &&
                end.points.isNotEmpty =>
          _alignLines(start, end),
        _ when canLerpMarks(from, to) => (from, to),
        _ => morphMarks(from, to),
      };

  static (Mark, Mark) _reversed((Mark, Mark) step) => (step.$2, step.$1);

  /// Among [marks], the one whose color is closest to that of [mark], when
  /// close enough to be seen as the same series. Transparency does not count:
  /// measures are often a lighter shade of their line.
  static Mark? _sameColor(Mark mark, List<Mark> marks) {
    final color = colorOf(mark);
    double distance(Mark other) {
      final otherColor = colorOf(other);
      return math.sqrt(
        math.pow(color.r - otherColor.r, 2) +
            math.pow(color.g - otherColor.g, 2) +
            math.pow(color.b - otherColor.b, 2),
      );
    }

    final closest = marks.fold<Mark?>(
      null,
      (closest, other) => closest == null || distance(other) < distance(closest)
          ? other
          : closest,
    );
    return closest != null && distance(closest) <= _sameColorDistance
        ? closest
        : null;
  }

  /// Out of √3, between black and white.
  static const _sameColorDistance = 0.1;

  static (PathMark, PathMark) _alignLines(PathMark start, PathMark end) {
    final pointCount = math.max(start.points.length, end.points.length) ~/ 2;
    return (
      _copyPath(start, points: densify(start.points, pointCount)),
      _copyPath(end, points: densify(end.points, pointCount)),
    );
  }

  static PathMark _copyPath(PathMark mark, {required Float64List points}) =>
      PathMark(
        key: mark.key,
        points: points,
        color: mark.color,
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
      (final ShapesMark start, final ShapesMark end) =>
        start.shapes.length == end.shapes.length &&
            [
              for (var i = 0; i < start.shapes.length; i++)
                start.shapes[i].length == end.shapes[i].length,
            ].every((same) => same),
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
        radii: start.radii == null && end.radii == null
            ? null
            : _lerpCoordinates(_radiiOf(start), _radiiOf(end), progress),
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
    (final ShapesMark start, final ShapesMark end) => ShapesMark(
        key: end.key,
        shapes: [
          for (var i = 0; i < end.shapes.length; i++)
            _lerpCoordinates(start.shapes[i], end.shapes[i], progress),
        ],
        color: Color.lerp(start.color, end.color, progress)!,
        strokeWidths:
            _lerpCoordinates(start.strokeWidths, end.strokeWidths, progress),
      ),
    _ => to,
  };
}

/// The radius of each point of [mark].
Float64List _radiiOf(PointsMark mark) {
  if (mark.radii case final radii?) return radii;
  final count = mark.positions.length ~/ 2;
  return Float64List(count)..fillRange(0, count, mark.radius);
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
