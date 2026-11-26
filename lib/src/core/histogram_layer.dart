import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';
import 'linear_scale.dart';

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
    final edges = this.edges ?? _roundEdges(finite);
    if (edges.length < 2) return const [];
    final counts = List.filled(edges.length - 1, 0);
    for (final value in finite) {
      if (value < edges.first || value > edges.last) continue;
      // The last bin also holds the values at its end.
      var bin = _upperBound(edges, value) - 1;
      bin = math.min(bin, counts.length - 1);
      counts[bin]++;
    }
    return [
      for (var i = 0; i < counts.length; i++)
        (min: edges[i], max: edges[i + 1], count: counts[i]),
    ];
  }

  /// The index of the first edge above [value].
  static int _upperBound(List<double> edges, double value) {
    var (low, high) = (0, edges.length);
    while (low < high) {
      final middle = (low + high) ~/ 2;
      if (edges[middle] <= value) {
        low = middle + 1;
      } else {
        high = middle;
      }
    }
    return low;
  }

  /// Round edges around [values], about [binCount] bins apart.
  List<double> _roundEdges(List<double> values) {
    if (values.isEmpty) return const [];
    final (low, high) = (values.reduce(math.min), values.reduce(math.max));
    if (low == high) return [low - 0.5, high + 0.5];
    final ticks = LinearScale(low, high).ticks(binCount);
    final step = ticks.length >= 2 ? ticks[1] - ticks[0] : high - low;
    final first = (low / step).floor() * step;
    // The last bin holds the values at its end: enough bins to reach high.
    final count = math.max(1, ((high - first) / step - 1e-9).ceil());
    return [
      for (var i = 0; i <= count; i++)
        // Without rounding errors: 0.30000000000000004 is 0.3.
        double.parse((first + i * step).toStringAsPrecision(12)),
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
