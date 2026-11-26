import 'dart:math' as math;
import 'dart:typed_data';

import 'binning.dart';
import 'color_scale.dart';
import 'core.dart';
import 'xy_layer.dart';

/// A bin of a [Histogram2DLayer]: the rectangle it covers, and how many
/// points fall in it.
typedef Histogram2DBin = ({DataRange x, DataRange y, int count});

/// Where points crowd: the plot is cut into a grid of bins, and each bin is
/// colored by how many points fall in it, from the start of [colorScale]
/// for none to its end for the fullest. A scatter of so many points that
/// they cover each other.
///
/// The points come as two lists, or as [items] of any type: see [XYLayer].
/// The bins start and end at round values, like the ticks of an axis:
/// about [xBinCount] along x and [yBinCount] along y, unless [xEdges] and
/// [yEdges] say where they are. The empty bins are left out.
///
/// A `ColorBar.blend` with [countRange] and [colorScale] tells what the
/// colors stand for. The pointer hits a bin: its [ChartHit] has its
/// [Histogram2DBin] as item.
final class Histogram2DLayer<T> extends XYLayer<T> {
  const Histogram2DLayer({
    required super.key,
    required super.x,
    required super.y,
    this.xBinCount = 20,
    this.yBinCount = 20,
    this.xEdges,
    this.yEdges,
    this.colorScale = ColorScale.viridis,
    this.colorRange,
    this.label,
  });

  const Histogram2DLayer.from(
    super.items, {
    required super.key,
    required super.x,
    required super.y,
    this.xBinCount = 20,
    this.yBinCount = 20,
    this.xEdges,
    this.yEdges,
    this.colorScale = ColorScale.viridis,
    this.colorRange,
    this.label,
  }) : super.from();

  /// About how many bins to cut the range of x into.
  final int xBinCount;

  /// About how many bins to cut the range of y into.
  final int yBinCount;

  /// Where the bins start and end along x, in ascending order, instead of
  /// [xBinCount] round ones. Points outside of them are left out.
  final List<double>? xEdges;

  /// Where the bins start and end along y, like [xEdges].
  final List<double>? yEdges;

  /// The colors of the counts, from none to the most.
  final ColorScale colorScale;

  /// The counts the ends of [colorScale] stand for, or null for [countRange].
  final DataRange? colorRange;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// The bins with at least a point, column by column.
  List<Histogram2DBin> get bins {
    final xs = <double>[];
    final ys = <double>[];
    for (var i = 0; i < length; i++) {
      final (x, y) = (xAt(i), yAt(i));
      if (!x.isFinite || !y.isFinite) continue;
      xs.add(x);
      ys.add(y);
    }
    final xEdges = this.xEdges ?? roundEdges(xs, xBinCount);
    final yEdges = this.yEdges ?? roundEdges(ys, yBinCount);
    if (xEdges.length < 2 || yEdges.length < 2) return const [];
    final rows = yEdges.length - 1;
    final counts = List.filled((xEdges.length - 1) * rows, 0);
    for (var i = 0; i < xs.length; i++) {
      if ((binOf(xEdges, xs[i]), binOf(yEdges, ys[i]))
          case (final column?, final row?)) {
        counts[column * rows + row]++;
      }
    }
    return [
      for (var i = 0; i < counts.length; i++)
        if (counts[i] > 0)
          (
            x: (min: xEdges[i ~/ rows], max: xEdges[i ~/ rows + 1]),
            y: (min: yEdges[i % rows], max: yEdges[i % rows + 1]),
            count: counts[i],
          ),
    ];
  }

  /// From no point to the number of points of the fullest bin.
  DataRange get countRange => (
        min: 0,
        max: bins.fold(0, (most, bin) => math.max(most, bin.count)).toDouble(),
      );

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
    final bins = this.bins;
    final range = colorRange ?? countRange;
    final corners = Float64List(bins.length * 4);
    for (final (i, bin) in bins.indexed) {
      corners.setAll(i * 4, [bin.x.min, bin.y.min, bin.x.max, bin.y.max]);
    }
    final colors = [
      for (final bin in bins) colorScale.at(positionIn(range, bin.count)),
    ];
    return [
      RectsMark(
        key: key,
        corners: corners,
        color: colorScale.at(0.5),
        colors: colors,
        // A bin moves to the bin of the same place, whatever comes in or
        // leaves.
        itemKeys: [for (final bin in bins) (bin.x.min, bin.y.min)],
      ),
    ];
  }
}
