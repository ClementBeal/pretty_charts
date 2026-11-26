import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'area_layer.dart';
import 'core.dart';

/// How dense [values] are at each of [points] values evenly spread over
/// their range, and [cut] bandwidths beyond it on each side: a smooth
/// histogram, whose area is 1.
///
/// Each value adds a bell curve (a Gaussian kernel) [bandwidth] wide around
/// it; by default, the bandwidth of Scott's rule, as SciPy and seaborn
/// choose it: the standard deviation of the values times their number to
/// the power -1/5. NaN and infinite values are left out; with none left,
/// both lists are empty.
///
/// ```dart
/// final (:x, :density) = kernelDensityOf([1, 2, 2, 3, 7]);
/// ```
({List<double> x, List<double> density}) kernelDensityOf(
  List<double> values, {
  double? bandwidth,
  int points = 100,
  double cut = 2,
}) {
  final finite = [
    for (final value in values)
      if (value.isFinite) value,
  ];
  if (finite.isEmpty || points < 2) return (x: const [], density: const []);
  final h = bandwidth ?? scottBandwidth(finite);
  final (low, high) = (finite.reduce(math.min), finite.reduce(math.max));
  final (start, end) = (low - cut * h, high + cut * h);
  final x = [
    for (var i = 0; i < points; i++) start + (end - start) * i / (points - 1),
  ];
  // The integral of each bell curve is 1: their sum, divided by their
  // number, has an area of 1 too.
  final norm = 1 / (finite.length * h * math.sqrt(2 * math.pi));
  return (
    x: x,
    density: [
      for (final at in x)
        norm *
            finite.fold(0.0, (sum, value) {
              final distance = (at - value) / h;
              return sum + math.exp(-distance * distance / 2);
            }),
    ],
  );
}

/// The bandwidth of Scott's rule for [values]: their standard deviation
/// times their number to the power -1/5. When they are all the same, 1, so
/// that their density is a bell curve rather than nothing.
double scottBandwidth(List<double> values) {
  final mean = values.fold(0.0, (sum, value) => sum + value) / values.length;
  final variance = values.length < 2
      ? 0.0
      : values.fold(
              0.0, (sum, value) => sum + (value - mean) * (value - mean)) /
          (values.length - 1);
  final deviation = math.sqrt(variance);
  return deviation > 0
      ? deviation * math.pow(values.length, -0.2).toDouble()
      : 1;
}

/// How values spread, as a smooth curve: the density of the values, a
/// histogram without bins. See [kernelDensityOf].
///
/// Several samples compare best as several layers in the same chart, each
/// [filled] with a see-through shade of its color:
///
/// ```dart
/// layers: [
///   DensityLayer(key: 'cats', values: weightsOfCats, color: Colors.teal),
///   DensityLayer(key: 'dogs', values: weightsOfDogs, color: Colors.orange),
/// ]
/// ```
///
/// The pointer hits a point of the curve: its [ChartHit] has the value and
/// its density as x and y.
final class DensityLayer extends ChartLayer {
  const DensityLayer({
    required super.key,
    required this.values,
    required this.color,
    this.label,
    this.bandwidth,
    this.filled = true,
    this.strokeWidth = 2,
    this.points = 100,
  });

  final List<double> values;

  /// Of the curve; the area under it is a see-through shade of it.
  final Color color;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// How wide the bell curve around each value is, in data units along x;
  /// by default, the bandwidth of Scott's rule. Wider is smoother.
  final double? bandwidth;

  /// Whether the area under the curve is filled.
  final bool filled;

  /// In pixels.
  final double strokeWidth;

  /// How many points the curve goes through.
  final int points;

  /// The key of the area under the curve: the curve itself has [key].
  Object get areaKey => (key, #area);

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (label: label, symbol: LegendSymbol.line, color: color),
        null => null,
      };

  @override
  List<Mark> build() {
    final (:x, :density) =
        kernelDensityOf(values, bandwidth: bandwidth, points: points);
    final curve = Float64List(x.length * 2);
    final bottom = Float64List(x.length * 2);
    for (var i = 0; i < x.length; i++) {
      curve
        ..[i * 2] = x[i]
        ..[i * 2 + 1] = density[i];
      bottom[i * 2] = x[i];
    }
    return [
      if (filled)
        ShapesMark(
          key: areaKey,
          shapes: [areaBetween(curve, bottom)],
          color: color.withValues(alpha: color.a * 0.25),
          strokeWidths: Float64List(1),
        ),
      PathMark(key: key, points: curve, color: color, strokeWidth: strokeWidth),
    ];
  }
}
