import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;

import 'core.dart';

/// The regions and the lines of [mark], worked out once per grid of values
/// and levels: while a mark fades in or out, they are not worked out again
/// at each frame.
Contours contoursOf(ContourMark mark) {
  if (_cache[mark.values] case (final cached, final contours)
      when cached.columns == mark.columns &&
          cached.x == mark.x &&
          cached.y == mark.y &&
          listEquals(cached.levels, mark.levels)) {
    return contours;
  }
  final contours = Contours(mark);
  _cache[mark.values] = (mark, contours);
  return contours;
}

final _cache = Expando<(ContourMark, Contours)>('contours');

/// The value at [index] of [count] even steps across [range].
double stepAcross(DataRange range, int index, int count) =>
    range.min + (range.max - range.min) * index / (count - 1);

/// The pieces of [line], broken by NaN, as their first point and the one
/// after their last.
List<(int, int)> linePieces(Float64List line) {
  final pieces = <(int, int)>[];
  var start = 0;
  final count = line.length ~/ 2;
  for (var i = 0; i <= count; i++) {
    if (i == count || line[i * 2].isNaN) {
      if (i > start) pieces.add((start, i));
      start = i + 1;
    }
  }
  return pieces;
}

/// A corner of a piece of a cell: where it is, and the value there.
typedef _Vertex = ({double x, double y, double value});

/// The regions and the lines of a grid, cell by cell.
///
/// A cell that a level crosses is cut into four triangles around its
/// middle, whose value is the mean of its corners: within a triangle, the
/// value changes linearly, so that a level cuts it along a single straight
/// line. A region is a triangle clipped to the values between two levels; a
/// line, where the triangles were cut. Both come from the same triangles:
/// the lines are exactly the edges of the regions, and the regions neither
/// overlap nor leave gaps, even in a cell whose opposite corners are above
/// the level and the others below, where cutting the whole cell would be
/// ambiguous.
///
/// A cell with one corner missing keeps the triangle of its three others: the
/// values of a triangle, with nothing beyond a diagonal of the grid, are drawn
/// up to its side.
final class Contours {
  Contours(ContourMark mark)
      : _values = mark.values,
        _columns = mark.columns,
        levels = mark.levels,
        _xs = [
          for (var i = 0; i < mark.columns; i++)
            stepAcross(mark.x, i, mark.columns),
        ],
        _ys = [
          for (var j = 0; j < mark.rows; j++) stepAcross(mark.y, j, mark.rows),
        ],
        bands = [for (var i = 0; i <= mark.levels.length; i++) <Float64List>[]],
        lines = List.filled(mark.levels.length, Float64List(0)) {
    final segments = [for (final _ in levels) <(int, int)>[]];
    void addTriangle(List<_Vertex> triangle, List<int> edges) {
      final values = [for (final vertex in triangle) vertex.value];
      final low = _bandOf(values.reduce(math.min));
      final high = _bandOf(values.reduce(math.max));
      for (var band = low; band <= high; band++) {
        var piece = triangle;
        if (band > 0) piece = _clip(piece, levels[band - 1], above: true);
        if (band < levels.length) {
          piece = _clip(piece, levels[band], above: false);
        }
        if (piece.length >= 3) {
          bands[band].add(
            Float64List.fromList([
              for (final vertex in piece) ...[vertex.x, vertex.y],
            ]),
          );
        }
      }
      // A level is crossed when some corners are above it, and some not.
      for (var level = low; level < high; level++) {
        segments[level].add(_cut(values, edges, levels[level]));
      }
    }

    for (var j = 0; j + 1 < _rows; j++) {
      // Cells side by side within one region become one rectangle.
      int? runBand;
      var runStart = 0;
      void endRun(int i) {
        if (runBand case final band?) {
          bands[band].add(
            Float64List.fromList([
              _xs[runStart], _ys[j], _xs[i], _ys[j], //
              _xs[i], _ys[j + 1], _xs[runStart], _ys[j + 1],
            ]),
          );
        }
        runBand = null;
      }

      for (var i = 0; i + 1 < _columns; i++) {
        final corners = _cornersOf(i, j);
        final values = [for (final corner in corners) _values[corner]];
        _Vertex corner(int k) => (
              x: _xs[i + _cornerX[k]],
              y: _ys[j + _cornerY[k]],
              value: values[k],
            );
        final missing = [
          for (var k = 0; k < 4; k++)
            if (!values[k].isFinite) k,
        ];
        if (missing.isNotEmpty) {
          endRun(i);
          if (missing case [final k]) {
            final (a, b, c) = ((k + 1) % 4, (k + 2) % 4, (k + 3) % 4);
            addTriangle(
              [corner(a), corner(b), corner(c)],
              [
                _edgeKey(corners[a], corners[b]),
                _edgeKey(corners[b], corners[c]),
                _diagonalKey(corners.first, k),
              ],
            );
          }
          continue;
        }
        final low = _bandOf(values.reduce(math.min));
        final high = _bandOf(values.reduce(math.max));
        if (low == high) {
          if (runBand != low) {
            endRun(i);
            (runBand, runStart) = (low, i);
          }
          continue;
        }
        endRun(i);
        final middle = (
          x: (_xs[i] + _xs[i + 1]) / 2,
          y: (_ys[j] + _ys[j + 1]) / 2,
          value: values.reduce((sum, value) => sum + value) / 4,
        );
        // Around the cell, each triangle from a corner to the next one and
        // to the middle.
        for (var k = 0; k < 4; k++) {
          final next = (k + 1) % 4;
          // The edges of the triangle, in the same order as its corners.
          addTriangle(
            [corner(k), corner(next), middle],
            [
              _edgeKey(corners[k], corners[next]),
              _toMiddleKey(corners.first, next),
              _toMiddleKey(corners.first, k),
            ],
          );
        }
      }
      endRun(_columns - 1);
    }
    for (final (i, level) in levels.indexed) {
      lines[i] = _chain(segments[i], level);
    }
  }

  final Float64List _values;
  final int _columns;
  int get _rows => _ys.length;
  final List<double> levels;
  final List<double> _xs;
  final List<double> _ys;

  /// The regions of each band, from the one below the lowest level: as
  /// polygons, like the shapes of a [ShapesMark].
  final List<List<Float64List>> bands;

  /// The line of each level, its pieces broken by NaN, like the points of a
  /// [PathMark].
  final List<Float64List> lines;

  /// The corners of a cell around, from its bottom left one: x, y offsets.
  static const _cornerX = [0, 1, 1, 0];
  static const _cornerY = [0, 0, 1, 1];

  /// The indices in the grid of the corners of the cell ([i], [j]), around
  /// it from the bottom left one.
  List<int> _cornersOf(int i, int j) {
    final bottomLeft = j * _columns + i;
    return [
      bottomLeft,
      bottomLeft + 1,
      bottomLeft + _columns + 1,
      bottomLeft + _columns,
    ];
  }

  /// The band [value] is in: how many levels it reaches.
  int _bandOf(double value) {
    var band = 0;
    while (band < levels.length && value >= levels[band]) {
      band++;
    }
    return band;
  }

  /// [polygon] clipped to the values from [level] up when [above], else to
  /// those below it.
  static List<_Vertex> _clip(
    List<_Vertex> polygon,
    double level, {
    required bool above,
  }) {
    bool inside(_Vertex vertex) =>
        above ? vertex.value >= level : vertex.value < level;
    final clipped = <_Vertex>[];
    for (var k = 0; k < polygon.length; k++) {
      final (from, to) = (polygon[k], polygon[(k + 1) % polygon.length]);
      if (inside(from)) clipped.add(from);
      if (inside(from) != inside(to)) {
        final t = (level - from.value) / (to.value - from.value);
        clipped.add((
          x: from.x + (to.x - from.x) * t,
          y: from.y + (to.y - from.y) * t,
          value: level,
        ));
      }
    }
    return clipped;
  }

  /// Where the line of [level] cuts a triangle of [values] at its corners
  /// and [edges] between them, from the edge where it leaves the values
  /// above the level, going around the triangle, to the edge where it comes
  /// back. The values above stay on the left of the segment, so that the
  /// segments of neighbor triangles follow each other.
  (int, int) _cut(List<double> values, List<int> edges, double level) {
    int? leaving;
    int? coming;
    for (var k = 0; k < 3; k++) {
      final (fromAbove, toAbove) =
          (values[k] >= level, values[(k + 1) % 3] >= level);
      if (fromAbove && !toAbove) leaving = edges[k];
      if (!fromAbove && toAbove) coming = edges[k];
    }
    return (leaving!, coming!);
  }

  /// An edge of the grid, between two neighbor points, by the one closer to
  /// the start of the grid and its direction: to the right or upward.
  int _edgeKey(int a, int b) {
    final (low, high) = (math.min(a, b), math.max(a, b));
    return low * 2 + (high == low + 1 ? 0 : 1);
  }

  /// The edge from the corner [k] of the cell whose bottom left corner is
  /// [bottomLeft], to its middle: after all the edges of the grid.
  int _toMiddleKey(int bottomLeft, int k) =>
      _values.length * 2 + bottomLeft * 4 + k;

  /// The diagonal of the cell whose bottom left corner is [bottomLeft], facing
  /// its [missing] corner: after all the edges to a middle.
  int _diagonalKey(int bottomLeft, int missing) =>
      _values.length * 6 + bottomLeft * 4 + missing;

  /// Where the line of [level] crosses the edge of [key].
  (double, double) _crossing(int key, double level) {
    if (key >= _values.length * 6) {
      final (bottomLeft, missing) = (
        (key - _values.length * 6) ~/ 4,
        (key - _values.length * 6) % 4,
      );
      final (i, j) = (bottomLeft % _columns, bottomLeft ~/ _columns);
      final corners = _cornersOf(i, j);
      final (from, to) = ((missing + 1) % 4, (missing + 3) % 4);
      final t = (level - _values[corners[from]]) /
          (_values[corners[to]] - _values[corners[from]]);
      double between(double a, double b) => a + (b - a) * t;
      return (
        between(_xs[i + _cornerX[from]], _xs[i + _cornerX[to]]),
        between(_ys[j + _cornerY[from]], _ys[j + _cornerY[to]]),
      );
    }
    if (key >= _values.length * 2) {
      final (bottomLeft, k) = (
        (key - _values.length * 2) ~/ 4,
        (key - _values.length * 2) % 4,
      );
      final (i, j) = (bottomLeft % _columns, bottomLeft ~/ _columns);
      final corners = _cornersOf(i, j);
      final middle =
          corners.fold(0.0, (sum, corner) => sum + _values[corner]) / 4;
      final value = _values[corners[k]];
      final t = (level - value) / (middle - value);
      final (x, y) = (_xs[i + _cornerX[k]], _ys[j + _cornerY[k]]);
      return (
        x + ((_xs[i] + _xs[i + 1]) / 2 - x) * t,
        y + ((_ys[j] + _ys[j + 1]) / 2 - y) * t,
      );
    }
    final low = key ~/ 2;
    final high = key.isEven ? low + 1 : low + _columns;
    final t = (level - _values[low]) / (_values[high] - _values[low]);
    final (i, j) = (low % _columns, low ~/ _columns);
    return key.isEven
        ? (_xs[i] + (_xs[i + 1] - _xs[i]) * t, _ys[j])
        : (_xs[i], _ys[j] + (_ys[j + 1] - _ys[j]) * t);
  }

  /// [segments] joined into lines, broken by NaN between them: each one
  /// goes on from where another one stops. A line that comes back where it
  /// started is closed.
  Float64List _chain(List<(int, int)> segments, double level) {
    final startingAt = {
      for (final (k, segment) in segments.indexed) segment.$1: k,
    };
    final ends = {for (final segment in segments) segment.$2};
    final used = List.filled(segments.length, false);
    final points = <double>[];

    void follow(int first) {
      if (points.isNotEmpty) points.addAll([double.nan, double.nan]);
      final (startX, startY) = _crossing(segments[first].$1, level);
      points.addAll([startX, startY]);
      int? k = first;
      while (k != null && !used[k]) {
        used[k] = true;
        final (endX, endY) = _crossing(segments[k].$2, level);
        points.addAll([endX, endY]);
        k = startingAt[segments[k].$2];
      }
    }

    // Lines that stop at the edge of the grid first, then closed ones.
    for (final (k, segment) in segments.indexed) {
      if (!used[k] && !ends.contains(segment.$1)) follow(k);
    }
    for (var k = 0; k < segments.length; k++) {
      if (!used[k]) follow(k);
    }
    return Float64List.fromList(points);
  }
}
