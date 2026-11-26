import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';
import 'quiver_layer.dart';

/// A vector field as the lines it flows along, evenly spread, with an arrow
/// on each pointing the way it flows: the wind over a map, the current of a
/// river, the field around magnets.
///
/// The field comes as a [VectorField], or as a grid of vectors, [columns]
/// per row from the bottom row, the vector between the points of the grid
/// blending those around it. Either covers [x] and [y], in data units:
///
/// ```dart
/// StreamlineLayer.function(
///   (x, y) => (1 - x * x + y, -1 - x - y * y),
///   key: 'flow',
///   x: (min: -3, max: 3),
///   y: (min: -3, max: 3),
///   color: Colors.indigo,
/// )
/// ```
///
/// The lines start from the edges of the plot inward, and each one stops
/// where it comes too close to another, leaves [x] and [y], or reaches a
/// point where the field is 0: about 30 × [density] lines go across the
/// plot.
///
/// The pointer hits a point of a line: its [ChartHit] has its x and y.
final class StreamlineLayer extends ChartLayer {
  const StreamlineLayer({
    required super.key,
    required List<double> u,
    required List<double> v,
    required int columns,
    required this.x,
    required this.y,
    this.color = const Color(0xFF1F77B4),
    this.strokeWidth = 1.5,
    this.density = 1,
    this.arrows = true,
    this.label,
  })  : _u = u,
        _v = v,
        _columns = columns,
        _field = null;

  const StreamlineLayer.function(
    VectorField field, {
    required super.key,
    required this.x,
    required this.y,
    this.color = const Color(0xFF1F77B4),
    this.strokeWidth = 1.5,
    this.density = 1,
    this.arrows = true,
    this.label,
  })  : _field = field,
        _u = null,
        _v = null,
        _columns = 0;

  final List<double>? _u;
  final List<double>? _v;
  final int _columns;
  final VectorField? _field;

  /// The range the field covers along x.
  final DataRange x;

  /// The range the field covers along y.
  final DataRange y;

  final Color color;

  /// In pixels.
  final double strokeWidth;

  /// How close the lines are: 2 draws twice as many across the plot.
  final double density;

  /// Whether each line has an arrow in its middle, pointing the way the
  /// field flows.
  final bool arrows;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// The key of the arrows: the lines themselves have [key].
  Object get arrowsKey => (key, #arrows);

  /// The shortest line kept, as a share of the size of the plot.
  static const _minLength = 0.1;

  /// The vector at ([x], [y]): computed, or blended between the four points
  /// of the grid around it.
  (double, double) _vectorAt(double x, double y) {
    if (_field case final field?) return field(x, y);
    final (u, v, columns) = (_u!, _v!, _columns);
    final rows = u.length ~/ columns;
    assert(
      columns > 1 && rows > 1 && u.length == v.length,
      'u and v must fill at least two whole rows of columns values',
    );
    final column =
        ((x - this.x.min) / (this.x.max - this.x.min) * (columns - 1))
            .clamp(0.0, columns - 1.0);
    final row = ((y - this.y.min) / (this.y.max - this.y.min) * (rows - 1))
        .clamp(0.0, rows - 1.0);
    final (left, bottom) = (
      math.min(column.floor(), columns - 2),
      math.min(row.floor(), rows - 2),
    );
    final (across, up) = (column - left, row - bottom);
    double blend(List<double> values) {
      double at(int i, int j) => values[j * columns + i];
      return (at(left, bottom) * (1 - across) + at(left + 1, bottom) * across) *
              (1 - up) +
          (at(left, bottom + 1) * (1 - across) +
                  at(left + 1, bottom + 1) * across) *
              up;
    }

    return (blend(u), blend(v));
  }

  /// The lines, each as its points in data units, in the direction of the
  /// field.
  ///
  /// The way of Matplotlib: the plot, as a square from 0 to 1, is cut into
  /// cells, and a line may not enter a cell another line went through, nor
  /// one it went through itself. From the middle of each cell still empty,
  /// from the edges inward, a line is traced forward and backward, a small
  /// step at a time, each step along the field at its middle; a line too
  /// short is dropped.
  List<List<Offset>> get lines {
    final cellCount = math.max(1, (30 * density).round());
    final taken = List.filled(cellCount * cellCount, false);
    final (xSpan, ySpan) = (x.max - x.min, y.max - y.min);
    if (xSpan <= 0 || ySpan <= 0) return const [];
    final step = 0.2 / cellCount;
    final maxSteps = 4 * cellCount * 10;

    // The direction of the field at a point of the square, as a step of
    // length 1, or null where it has none.
    Offset? directionAt(Offset point, double sign) {
      final (u, v) = _vectorAt(
        x.min + point.dx * xSpan,
        y.min + point.dy * ySpan,
      );
      final vector = Offset(u / xSpan, v / ySpan) * sign;
      final length = vector.distance;
      return length.isFinite && length > 1e-12 ? vector / length : null;
    }

    int? cellOf(Offset point) => point.dx < 0 ||
            point.dx > 1 ||
            point.dy < 0 ||
            point.dy > 1
        ? null
        : math.min(point.dy * cellCount, cellCount - 1.0).floor() * cellCount +
            math.min(point.dx * cellCount, cellCount - 1.0).floor();

    // From [start], until it must stop: the points after [start]. The
    // cells it enters are added to [cells], those of the line so far.
    List<Offset> trace(Offset start, double sign, Set<int> cells) {
      final points = <Offset>[];
      var (point, cell) = (start, cellOf(start)!);
      for (var i = 0; i < maxSteps; i++) {
        final direction = directionAt(point, sign);
        if (direction == null) break;
        final middle = directionAt(point + direction * (step / 2), sign);
        if (middle == null) break;
        final next = point + middle * step;
        final nextCell = cellOf(next);
        if (nextCell == null) break;
        if (nextCell != cell) {
          if (taken[nextCell] || !cells.add(nextCell)) break;
          cell = nextCell;
        }
        points.add(next);
        point = next;
      }
      return points;
    }

    final lines = <List<Offset>>[];
    for (final seed in _seedsFromEdges(cellCount)) {
      if (taken[seed]) continue;
      final start = Offset(
        (seed % cellCount + 0.5) / cellCount,
        (seed ~/ cellCount + 0.5) / cellCount,
      );
      final cells = {seed};
      final backward = trace(start, -1, cells);
      final forward = trace(start, 1, cells);
      final line = [...backward.reversed, start, ...forward];
      var length = 0.0;
      for (var i = 1; i < line.length; i++) {
        length += (line[i] - line[i - 1]).distance;
      }
      if (length < _minLength) continue;
      for (final cell in cells) {
        taken[cell] = true;
      }
      lines.add([
        for (final point in line)
          Offset(x.min + point.dx * xSpan, y.min + point.dy * ySpan),
      ]);
    }
    return lines;
  }

  /// The cells of a square of [count] by [count], those along its edges
  /// first, then ring after ring inward.
  static Iterable<int> _seedsFromEdges(int count) sync* {
    for (var ring = 0; ring < (count + 1) ~/ 2; ring++) {
      final (low, high) = (ring, count - 1 - ring);
      for (var i = low; i <= high; i++) {
        yield low * count + i;
      }
      for (var j = low + 1; j <= high; j++) {
        yield j * count + high;
      }
      if (high > low) {
        for (var i = high - 1; i >= low; i--) {
          yield high * count + i;
        }
        for (var j = high - 1; j > low; j--) {
          yield j * count + low;
        }
      }
    }
  }

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (label: label, symbol: LegendSymbol.line, color: color),
        null => null,
      };

  @override
  List<Mark> build() {
    final lines = this.lines;
    final points = <double>[];
    for (final line in lines) {
      for (final point in line) {
        points.addAll([point.dx, point.dy]);
      }
      points.addAll([double.nan, double.nan]);
    }
    return [
      PathMark(
        key: key,
        points: Float64List.fromList(points),
        color: color,
        strokeWidth: strokeWidth,
      ),
      if (arrows)
        ShapesMark(
          key: arrowsKey,
          shapes: [for (final line in lines) _arrowOf(line)],
          color: color,
          strokeWidths: Float64List(lines.length),
        ),
    ];
  }

  /// A small triangle in the middle of [line], pointing along it.
  Float64List _arrowOf(List<Offset> line) {
    final (xSpan, ySpan) = (x.max - x.min, y.max - y.min);
    // In the square from 0 to 1, so that it is not stretched there.
    Offset toSquare(Offset point) =>
        Offset((point.dx - x.min) / xSpan, (point.dy - y.min) / ySpan);
    final middle = line.length ~/ 2;
    final tip = toSquare(line[middle]);
    final before = toSquare(line[math.max(0, middle - 1)]);
    final along = tip - before;
    final direction = along.distance > 0 ? along / along.distance : Offset.zero;
    final across = Offset(-direction.dy, direction.dx);
    final size = 0.4 / math.max(1, (30 * density).round());
    final base = tip - direction * size;
    return Float64List.fromList([
      for (final point in [
        base + across * (size * 0.5),
        tip,
        base - across * (size * 0.5)
      ]) ...[x.min + point.dx * xSpan, y.min + point.dy * ySpan],
    ]);
  }
}
