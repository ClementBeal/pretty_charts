import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'color_scale.dart';
import 'contours.dart';
import 'core.dart';

/// A height at each point of a grid, as a surface over x and y in a
/// `Cartesian3D`: hills and valleys, colored by height and lit from the
/// upper left so that their slopes show.
///
/// The heights come as a grid, [columns] values per row, the first row at
/// the bottom; or from a function of x and y, computed on a grid. The grid
/// covers [x] and [y] in data coordinates:
///
/// ```dart
/// Chart(
///   coord: Cartesian3D(x: LinearScale.auto(), y: LinearScale.auto(),
///       z: LinearScale.auto()),
///   axes: [Cartesian3DAxis()],
///   layers: [
///     SurfaceLayer.function(
///       (x, y) => math.sin(x) * math.cos(y),
///       key: 'waves',
///       x: (min: -3, max: 3),
///       y: (min: -3, max: 3),
///     ),
///   ],
///   interactive: true,
/// )
/// ```
///
/// In a `Cartesian`, the surface is seen from above: a map of its colors, a
/// heatmap. A chart going from one coord to the other raises the map into
/// the surface, or flattens it.
///
/// The pointer hits the point of the grid nearest to it on the cell in
/// front: its [ChartHit] has its x, y and z, the height.
///
/// When the heights change, the surface moves to its new shape, as long as
/// the grid has as many points; else the old surface fades out as the new
/// one fades in.
final class SurfaceLayer extends ChartLayer {
  const SurfaceLayer({
    required super.key,
    required List<double> values,
    required int columns,
    required this.x,
    required this.y,
    this.colorScale = ColorScale.viridis,
    this.colorRange,
    this.meshColor,
    this.meshWidth = 0.5,
    this.label,
  })  : _values = values,
        _columns = columns,
        _function = null,
        _resolution = 0;

  /// [function] is computed at [resolution] points along x and along y.
  const SurfaceLayer.function(
    double Function(double x, double y) function, {
    required super.key,
    required this.x,
    required this.y,
    int resolution = 40,
    this.colorScale = ColorScale.viridis,
    this.colorRange,
    this.meshColor,
    this.meshWidth = 0.5,
    this.label,
  })  : _function = function,
        _resolution = resolution,
        _values = null,
        _columns = 0;

  final List<double>? _values;
  final int _columns;
  final double Function(double x, double y)? _function;
  final int _resolution;

  /// The range the grid covers along x: its first column at [x].min, its
  /// last one at [x].max.
  final DataRange x;

  /// The range the grid covers along y: its first row at [y].min, its last
  /// one at [y].max.
  final DataRange y;

  /// The colors of the heights, from the lowest to the highest.
  final ColorScale colorScale;

  /// The heights the ends of [colorScale] stand for, or null for the
  /// smallest and largest heights: give the same range to several surfaces
  /// for the same height to have the same color in each.
  final DataRange? colorRange;

  /// The color of the lines along the rows and columns of the grid, or null
  /// for none. They show the shape of the surface where its colors do not
  /// change much, at the cost of drawing each cell on its own.
  final Color? meshColor;

  /// In pixels.
  final double meshWidth;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  ({Float64List values, int columns}) get _grid {
    if (_function case final function?) {
      final count = math.max(2, _resolution);
      return (
        values: Float64List.fromList([
          for (var j = 0; j < count; j++)
            for (var i = 0; i < count; i++)
              function(stepAcross(x, i, count), stepAcross(y, j, count)),
        ]),
        columns: count,
      );
    }
    return (values: Float64List.fromList(_values!), columns: _columns);
  }

  /// The smallest and the largest heights, or null when there are none.
  DataRange? get valueRange => _rangeOf(_grid.values);

  static DataRange? _rangeOf(Float64List values) {
    var (min, max) = (double.infinity, double.negativeInfinity);
    for (final value in values) {
      if (!value.isFinite) continue;
      min = math.min(min, value);
      max = math.max(max, value);
    }
    return min <= max ? (min: min, max: max) : null;
  }

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (
            label: label,
            symbol: LegendSymbol.box,
            color: colorScale.at(0.5),
          ),
        null => null,
      };

  @override
  List<Mark> build() {
    final (:values, :columns) = _grid;
    assert(
      columns > 0 && values.length % columns == 0,
      'values must fill whole rows of columns values',
    );
    final range = colorRange ?? _rangeOf(values);
    Color colorOf(double value) => switch (range) {
          _ when !value.isFinite => const Color(0x00000000),
          (:final min, :final max) when max > min =>
            colorScale.at((value - min) / (max - min)),
          _ => colorScale.at(0.5),
        };
    return [
      SurfaceMark(
        key: key,
        values: values,
        columns: columns,
        x: x,
        y: y,
        colors: [for (final value in values) colorOf(value)],
        meshColor: meshColor,
        meshWidth: meshWidth,
      ),
    ];
  }
}
