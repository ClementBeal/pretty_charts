import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'binning.dart';
import 'color_scale.dart';
import 'core.dart';
import 'xy_layer.dart';

/// A bin of a [HexbinLayer]: the middle of its hexagon, and how many points
/// fall in it.
typedef HexBin = ({double x, double y, int count});

/// Where points crowd, as hexagons: the plot is paved with hexagons, and
/// each one is colored by how many points fall in it, from the start of
/// [colorScale] for the fewest to its end for the most. Like a
/// [Histogram2DLayer], with bins that tell less of a grid.
///
/// The points come as two lists, or as [items] of any type: see [XYLayer].
/// [gridSize] hexagons go across the range of x. The layer does not know
/// the size of the plot: [aspectRatio] tells it, so that the hexagons come
/// out regular when the plot shows the range of the points. The hexagons
/// with fewer than [minCount] points are left out.
///
/// A `ColorBar.blend` with [countRange] and [colorScale] tells what the
/// colors stand for. The pointer hits a hexagon: its [ChartHit] has its
/// [HexBin] as item.
final class HexbinLayer<T> extends XYLayer<T> {
  const HexbinLayer({
    required super.key,
    required super.x,
    required super.y,
    this.gridSize = 20,
    this.aspectRatio = 1,
    this.minCount = 1,
    this.colorScale = ColorScale.viridis,
    this.colorRange,
    this.label,
  });

  const HexbinLayer.from(
    super.items, {
    required super.key,
    required super.x,
    required super.y,
    this.gridSize = 20,
    this.aspectRatio = 1,
    this.minCount = 1,
    this.colorScale = ColorScale.viridis,
    this.colorRange,
    this.label,
  }) : super.from();

  /// How many hexagons go across the range of x.
  final int gridSize;

  /// The width of the plot over its height: 2 for a plot twice as wide as
  /// it is high. In a plot of another shape, the hexagons are stretched.
  final double aspectRatio;

  /// The fewest points a hexagon must have to be drawn.
  final int minCount;

  /// The colors of the counts, from the fewest to the most.
  final ColorScale colorScale;

  /// The counts the ends of [colorScale] stand for, or null for [countRange].
  final DataRange? colorRange;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// The hexagons with at least [minCount] points, and the sizes of all of
  /// them in data units: the width of a hexagon from side to side, and the
  /// radius from its middle to its top corner.
  ({List<HexBin> bins, double width, double radius}) get _hexagons {
    final xs = <double>[];
    final ys = <double>[];
    for (var i = 0; i < length; i++) {
      final (x, y) = (xAt(i), yAt(i));
      if (!x.isFinite || !y.isFinite) continue;
      xs.add(x);
      ys.add(y);
    }
    final (xRange, yRange) = (finiteRangeOf(xs), finiteRangeOf(ys));
    if (xRange == null || yRange == null) {
      return (bins: const [], width: 0, radius: 0);
    }
    // Worked out where the plot is [aspectRatio] wide and 1 high, so that
    // the hexagons are regular there: a range with no length takes 1.
    final xSpan = xRange.max > xRange.min ? xRange.max - xRange.min : 1.0;
    final ySpan = yRange.max > yRange.min ? yRange.max - yRange.min : 1.0;
    final width = aspectRatio / math.max(1, gridSize);
    final radius = width / math.sqrt(3);
    final rowHeight = radius * 3;

    // Two grids of middles: the second one half a hexagon right of and
    // half a row above the first. A point belongs to the nearest middle of
    // either.
    final counts = <(int, int, int), int>{};
    for (var i = 0; i < xs.length; i++) {
      final x = (xs[i] - xRange.min) / xSpan * aspectRatio;
      final y = (ys[i] - yRange.min) / ySpan;
      final (column, row) = ((x / width).round(), (y / rowHeight).round());
      final (shiftedColumn, shiftedRow) = (
        ((x - width / 2) / width).round(),
        ((y - rowHeight / 2) / rowHeight).round(),
      );
      final first = Offset(x - column * width, y - row * rowHeight).distance;
      final second = Offset(
        x - (shiftedColumn + 0.5) * width,
        y - (shiftedRow + 0.5) * rowHeight,
      ).distance;
      final cell =
          first <= second ? (0, column, row) : (1, shiftedColumn, shiftedRow);
      counts.update(cell, (count) => count + 1, ifAbsent: () => 1);
    }
    final bins = [
      for (final MapEntry(key: (shift, column, row), value: count)
          in counts.entries)
        if (count >= minCount)
          (
            x: xRange.min +
                (column + shift * 0.5) * width / aspectRatio * xSpan,
            y: yRange.min + (row + shift * 0.5) * rowHeight * ySpan,
            count: count,
          ),
    ]..sort((a, b) => a.x != b.x ? a.x.compareTo(b.x) : a.y.compareTo(b.y));
    return (
      bins: bins,
      width: width / aspectRatio * xSpan,
      radius: radius * ySpan,
    );
  }

  /// The hexagons with at least [minCount] points, column by column.
  List<HexBin> get bins => _hexagons.bins;

  /// From the fewest points of a hexagon drawn to the most.
  DataRange get countRange {
    final bins = this.bins;
    if (bins.isEmpty) return (min: 0, max: 0);
    return (
      min: bins.map((bin) => bin.count).reduce(math.min).toDouble(),
      max: bins.map((bin) => bin.count).reduce(math.max).toDouble(),
    );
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
  Object? itemOfMark(Object markKey, int index) =>
      markKey == key ? bins.elementAtOrNull(index) : null;

  @override
  List<Mark> build() {
    final (:bins, :width, :radius) = _hexagons;
    final range = colorRange ?? countRange;
    final half = width / 2;
    return [
      ShapesMark(
        key: key,
        shapes: [
          for (final bin in bins)
            // Its top from left to right, then its bottom back.
            Float64List.fromList([
              bin.x - half, bin.y + radius / 2, //
              bin.x, bin.y + radius,
              bin.x + half, bin.y + radius / 2,
              bin.x + half, bin.y - radius / 2,
              bin.x, bin.y - radius,
              bin.x - half, bin.y - radius / 2,
            ]),
        ],
        color: colorScale.at(0.5),
        colors: [
          for (final bin in bins) colorScale.at(positionIn(range, bin.count)),
        ],
        strokeWidths: Float64List(bins.length),
      ),
    ];
  }
}
