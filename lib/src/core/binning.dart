import 'dart:math' as math;

import 'core.dart';
import 'linear_scale.dart';

/// Round edges of bins around [values], which are finite, about [binCount]
/// bins apart, like the ticks of an axis: n + 1 edges for n bins, the first
/// at or below the smallest value, the last at or above the largest.
List<double> roundEdges(List<double> values, int binCount) {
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

/// The bin of [edges], in ascending order, that [value] falls in, or null
/// outside of them. A value on the edge between two bins falls in the one
/// after it, except at the end of the last one.
int? binOf(List<double> edges, double value) {
  if (edges.length < 2 || value < edges.first || value > edges.last) {
    return null;
  }
  // The first edge above the value.
  var (low, high) = (0, edges.length);
  while (low < high) {
    final middle = (low + high) ~/ 2;
    if (edges[middle] <= value) {
      low = middle + 1;
    } else {
      high = middle;
    }
  }
  return math.min(low - 1, edges.length - 2);
}

/// The smallest and the largest of [values] that are finite, or null when
/// none is.
DataRange? finiteRangeOf(Iterable<double> values) {
  var (min, max) = (double.infinity, double.negativeInfinity);
  for (final value in values) {
    if (!value.isFinite) continue;
    min = math.min(min, value);
    max = math.max(max, value);
  }
  return min <= max ? (min: min, max: max) : null;
}

/// Where [value] is within [range], from 0 at its start to 1 at its end;
/// 0.5 when the range has no length.
double positionIn(DataRange range, num value) =>
    range.max > range.min ? (value - range.min) / (range.max - range.min) : 0.5;
