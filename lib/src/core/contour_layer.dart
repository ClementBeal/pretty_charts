import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'color_scale.dart';
import 'contours.dart';
import 'core.dart';
import 'linear_scale.dart';

/// A value at each point of a grid, as regions between levels filled with
/// colors and lines along the levels, as on a map of altitudes.
///
/// The values come as a grid, [columns] values per row, the first row at
/// the bottom; or from a function of x and y, computed on a grid. The grid
/// covers [x] and [y] in data coordinates, in any coord:
///
/// ```dart
/// final layer = ContourLayer.function(
///   (x, y) => math.sin(x) * math.cos(y),
///   key: 'waves',
///   x: (min: -3, max: 3),
///   y: (min: -3, max: 3),
/// );
/// Column(children: [
///   ColorBar.of(layer),
///   Expanded(child: Chart(coord: Cartesian(x: LinearScale.auto(),
///       y: LinearScale.auto()), layers: [layer])),
/// ])
/// ```
///
/// Between two points of the grid, the values change linearly: the lines
/// cross the edges of the grid where the level is, and the regions stop
/// there.
///
/// The pointer hits a region: its [ChartHit] has its range as item, a
/// [DataRange] open below the lowest level and above the highest one.
///
/// When the values change, the hills and valleys grow and shrink into their
/// new shapes, as long as there are as many levels; else the old contours
/// fade out as the new ones fade in.
final class ContourLayer extends ChartLayer {
  const ContourLayer({
    required super.key,
    required List<double> values,
    required int columns,
    required this.x,
    required this.y,
    this.levelCount = 10,
    this.levels,
    this.colorScale = ColorScale.viridis,
    this.filled = true,
    this.lineColor,
    this.lineWidth = 1,
    this.lineLabels = false,
    this.labelColor = const Color(0xFF212121),
    this.labelFontSize = 11,
  })  : _values = values,
        _columns = columns,
        _function = null,
        _resolution = 0;

  /// [function] is computed at [resolution] points along x and along y.
  const ContourLayer.function(
    double Function(double x, double y) function, {
    required super.key,
    required this.x,
    required this.y,
    int resolution = 100,
    this.levelCount = 10,
    this.levels,
    this.colorScale = ColorScale.viridis,
    this.filled = true,
    this.lineColor,
    this.lineWidth = 1,
    this.lineLabels = false,
    this.labelColor = const Color(0xFF212121),
    this.labelFontSize = 11,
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

  /// About how many levels to draw a line at, at round values between the
  /// smallest value and the largest, like the ticks of an axis.
  final int levelCount;

  /// The values to draw a line at, instead of [levelCount] round ones.
  final List<double>? levels;

  /// The colors of the regions, from the lowest one to the highest one.
  final ColorScale colorScale;

  /// Whether the regions between the levels are filled; when not, only the
  /// lines are drawn.
  final bool filled;

  /// The color of every line. When null, a light line over the regions when
  /// they are filled, else each line in the color of its level.
  final Color? lineColor;

  /// In pixels. No lines at 0.
  final double lineWidth;

  /// Whether the level of each line is written along it.
  final bool lineLabels;

  final Color labelColor;

  /// In pixels.
  final double labelFontSize;

  /// The key of the texts of the levels.
  Object get labelsKey => (key, #labels);

  _Grid get _grid {
    if (_function case final function?) {
      final count = math.max(2, _resolution);
      return _Grid(
        values: Float64List.fromList([
          for (var j = 0; j < count; j++)
            for (var i = 0; i < count; i++)
              function(stepAcross(x, i, count), stepAcross(y, j, count)),
        ]),
        columns: count,
        rows: count,
      );
    }
    return _Grid(
      values: Float64List.fromList(_values!),
      columns: _columns,
      rows: _values.length ~/ _columns,
    );
  }

  /// The smallest and the largest values, or null when there are none.
  DataRange? get valueRange => _grid.range;

  /// The levels the lines are drawn at, in ascending order: [levels], or
  /// [levelCount] round values strictly between the smallest value and the
  /// largest.
  List<double> get contourLevels => _levelsOf(_grid);

  List<double> _levelsOf(_Grid grid) {
    if (levels case final levels?) {
      return [
        for (final level in levels)
          if (level.isFinite) level,
      ]..sort();
    }
    final range = grid.range;
    if (range == null || range.min == range.max) return const [];
    return [
      for (final tick in LinearScale(range.min, range.max).ticks(levelCount))
        if (tick > range.min && tick < range.max) tick,
    ];
  }

  /// The color of each region, from the one below the lowest level to the
  /// one above the highest.
  List<Color> get bandColors => _bandColorsOf(contourLevels);

  List<Color> _bandColorsOf(List<double> levels) => [
        for (var band = 0; band <= levels.length; band++)
          colorScale.at(levels.isEmpty ? 0.5 : band / levels.length),
      ];

  /// The color of the line at the level [index] of [levels].
  Color _lineColorOf(List<double> levels, int index) =>
      lineColor ??
      (filled
          ? const Color(0x66FFFFFF)
          : colorScale.at((index + 0.5) / levels.length));

  @override
  Object? itemOfMark(Object markKey, int index) {
    if (markKey != key) return null;
    final levels = contourLevels;
    if (index > levels.length) return null;
    return (
      min: index == 0 ? double.negativeInfinity : levels[index - 1],
      max: index == levels.length ? double.infinity : levels[index],
    );
  }

  @override
  List<Mark> build() {
    final grid = _grid;
    assert(
      _function != null || grid.values.length == grid.columns * grid.rows,
      'values must fill whole rows of columns values',
    );
    final levels = _levelsOf(grid);
    final mark = ContourMark(
      key: key,
      values: grid.values,
      columns: grid.columns,
      x: x,
      y: y,
      levels: levels,
      bandColors: filled ? _bandColorsOf(levels) : null,
      lineColors: lineWidth > 0
          ? [for (var i = 0; i < levels.length; i++) _lineColorOf(levels, i)]
          : null,
      lineWidth: lineWidth,
    );
    return [
      mark,
      if (lineLabels && levels.isNotEmpty) _labels(contoursOf(mark), levels),
    ];
  }

  /// The level of each line written once along it, in the middle of each
  /// piece long enough.
  TextMark _labels(Contours contours, List<double> levels) {
    // Written like the ticks of an axis: the domain does not count.
    final texts = const LinearScale(0, 1).tickLabels(levels);
    final positions = <double>[];
    final labels = <String>[];
    for (final (i, line) in contours.lines.indexed) {
      for (final (start, end) in linePieces(line)) {
        if (end - start < _labeledPiecePoints) continue;
        final middle = (start + end) ~/ 2;
        positions.addAll([line[middle * 2], line[middle * 2 + 1]]);
        labels.add(texts[i]);
      }
    }
    return TextMark(
      key: labelsKey,
      positions: Float64List.fromList(positions),
      texts: labels,
      color: labelColor,
      fontSize: labelFontSize,
    );
  }

  /// A piece of line needs this many points for its level to be written.
  static const _labeledPiecePoints = 12;
}

final class _Grid {
  _Grid({required this.values, required this.columns, required this.rows});

  /// Row by row, from the bottom.
  final Float64List values;
  final int columns;
  final int rows;

  DataRange? get range {
    var (min, max) = (double.infinity, double.negativeInfinity);
    for (final value in values) {
      if (!value.isFinite) continue;
      min = math.min(min, value);
      max = math.max(max, value);
    }
    return min <= max ? (min: min, max: max) : null;
  }
}
