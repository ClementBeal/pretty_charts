import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'binning.dart';
import 'color_scale.dart';
import 'contours.dart';
import 'core.dart';
import 'linear_scale.dart';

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
/// With [contours], lines are drawn on the surface at round heights, as on
/// a map of altitudes; a `ContourLayer` of the same function draws them on
/// the floor of the box.
///
/// When the heights change, the surface moves to its new shape, as long as
/// the grid has as many points; else the old surface fades out as the new
/// one fades in.
final class SurfaceLayer extends ChartLayer {
  /// [values] fill the grid row by row, [columns] per row.
  ///
  /// Its points are evenly spread over [x] and [y], unless [xs] and [ys]
  /// place each of them, in the order of [values], for a surface over a
  /// triangle or a disc. A row with fewer points repeats its last one.
  ///
  /// [colors] gives each point its own color instead of the one of its
  /// height in [colorScale], to gray out a part of the surface.
  const SurfaceLayer({
    required super.key,
    required List<double> values,
    required int columns,
    required this.x,
    required this.y,
    List<double>? xs,
    List<double>? ys,
    List<Color>? colors,
    this.colorScale = ColorScale.viridis,
    this.colorRange,
    this.meshColor,
    this.meshWidth = 0.5,
    this.contours = false,
    this.levelCount = 10,
    this.levels,
    this.contourColor = const Color(0x99FFFFFF),
    this.contourWidth = 1,
    this.label,
  })  : _values = values,
        _columns = columns,
        _xs = xs,
        _ys = ys,
        _colors = colors,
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
    this.contours = false,
    this.levelCount = 10,
    this.levels,
    this.contourColor = const Color(0x99FFFFFF),
    this.contourWidth = 1,
    this.label,
  })  : _function = function,
        _resolution = resolution,
        _values = null,
        _xs = null,
        _ys = null,
        _colors = null,
        _columns = 0;

  final List<double>? _values;
  final int _columns;
  final List<double>? _xs;
  final List<double>? _ys;
  final List<Color>? _colors;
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
  /// change much.
  final Color? meshColor;

  /// In pixels.
  final double meshWidth;

  /// Whether lines are drawn on the surface where it crosses its levels:
  /// its contours, as on a map of altitudes.
  final bool contours;

  /// About how many levels to draw a line at, at round values between the
  /// lowest height and the highest, like the ticks of an axis.
  final int levelCount;

  /// The heights to draw a line at, instead of [levelCount] round ones.
  final List<double>? levels;

  /// The color of the lines of the levels.
  final Color contourColor;

  /// In pixels.
  final double contourWidth;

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
  DataRange? get valueRange => finiteRangeOf(_grid.values);

  /// The heights the lines of the contours are drawn at, in ascending order:
  /// [levels], or [levelCount] round values strictly between the lowest
  /// height and the highest. None without [contours].
  List<double> get contourLevels => _levelsOf(_grid.values);

  List<double> _levelsOf(Float64List values) {
    if (!contours) return const [];
    if (levels case final levels?) {
      return [
        for (final level in levels)
          if (level.isFinite) level,
      ]..sort();
    }
    final range = finiteRangeOf(values);
    if (range == null || range.min == range.max) return const [];
    return [
      for (final tick in LinearScale(range.min, range.max).ticks(levelCount))
        if (tick > range.min && tick < range.max) tick,
    ];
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
    assert(
      [_xs, _ys, _colors]
          .every((of) => (of?.length ?? values.length) == values.length),
      'xs, ys and colors must have as many items as values',
    );
    final range = colorRange ?? finiteRangeOf(values);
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
        xs: _xs == null ? null : Float64List.fromList(_xs),
        ys: _ys == null ? null : Float64List.fromList(_ys),
        colors: _colors ?? [for (final value in values) colorOf(value)],
        meshColor: meshColor,
        meshWidth: meshWidth,
        levels: _levelsOf(values),
        levelColor: contourColor,
        levelWidth: contourWidth,
      ),
    ];
  }
}
