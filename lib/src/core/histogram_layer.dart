import 'dart:typed_data';
import 'dart:ui';

import 'binning.dart';
import 'core.dart';

/// A bin of a [HistogramLayer]: from [min] to [max] along x, and how many
/// values fall in it.
typedef HistogramBin = ({double min, double max, int count});

/// How values spread: the range of the values is cut into bins, and each bin
/// is a bar as high as the number of values in it.
///
/// The bins start and end at round values, like the ticks of an axis: about
/// [binCount] of them, unless [edges] says where they are. A value on the
/// edge between two bins falls in the one after it, except at the end of the
/// last one.
///
/// When the values or the bins change, the bars move to their new heights;
/// with another number of bins, they split and merge.
///
/// The pointer hits a bar: its [ChartHit] has its [HistogramBin] as item.
final class HistogramLayer extends ChartLayer {
  const HistogramLayer({
    required super.key,
    required this.values,
    required this.color,
    this.label,
    this.binCount = 10,
    this.edges,
    this.density = false,
  });

  final List<double> values;

  final Color color;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// About how many bins to cut the range of the values into.
  final int binCount;

  /// Where the bins start and end, in ascending order, instead of
  /// [binCount] round ones: n + 1 edges make n bins. Values outside of them
  /// are left out.
  final List<double>? edges;

  /// Whether each bar is as high as the share of the values in its bin
  /// divided by its width, instead of their number: the area of all the
  /// bars is then 1, and histograms of samples of different sizes compare.
  final bool density;

  /// The bins, from left to right.
  List<HistogramBin> get bins {
    final finite = [
      for (final value in values)
        if (value.isFinite) value,
    ];
    final edges = this.edges ?? roundEdges(finite, binCount);
    if (edges.length < 2) return const [];
    final counts = List.filled(edges.length - 1, 0);
    for (final value in finite) {
      if (binOf(edges, value) case final bin?) counts[bin]++;
    }
    return [
      for (var i = 0; i < counts.length; i++)
        (min: edges[i], max: edges[i + 1], count: counts[i]),
    ];
  }

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (label: label, symbol: LegendSymbol.box, color: color),
        null => null,
      };

  @override
  HistogramBin? itemAt(int index) {
    final bins = this.bins;
    return index < bins.length ? bins[index] : null;
  }

  @override
  List<Mark> build() {
    final bins = this.bins;
    final total = bins.fold(0, (sum, bin) => sum + bin.count);
    final corners = Float64List(bins.length * 4);
    for (final (i, bin) in bins.indexed) {
      final height = density
          ? (total == 0 ? 0.0 : bin.count / total / (bin.max - bin.min))
          : bin.count.toDouble();
      corners.setAll(i * 4, [bin.min, 0, bin.max, height]);
    }
    return [
      RectsMark(
        key: key,
        corners: corners,
        color: color,
        // Bars side by side: a white line between them.
        borderColor: const Color(0xFFFFFFFF),
        borderWidth: 1,
      ),
    ];
  }
}
