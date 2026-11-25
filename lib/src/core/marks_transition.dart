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
    return [for (final mark in to) (fromByKey[mark.key], mark)];
  }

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
