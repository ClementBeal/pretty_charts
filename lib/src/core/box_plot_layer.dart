import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';

/// What a box of a [BoxPlotLayer] shows of its sample: its quartiles, the
/// ends of its whiskers, and the values beyond them.
typedef BoxStats = ({
  double low,
  double q1,
  double median,
  double q3,
  double high,
  List<double> outliers,
});

/// The quartiles of [values], and the ends of the whiskers: the smallest
/// and the largest value within [whiskerRange] times the distance between
/// the quartiles, beyond the box. The values further away are outliers.
///
/// The quartiles are interpolated between the values, as NumPy does by
/// default. NaN values are left out.
BoxStats boxStatsOf(List<double> values, {double whiskerRange = 1.5}) {
  final sorted = [
    for (final value in values)
      if (!value.isNaN) value,
  ]..sort();
  if (sorted.isEmpty) {
    return (
      low: double.nan,
      q1: double.nan,
      median: double.nan,
      q3: double.nan,
      high: double.nan,
      outliers: const [],
    );
  }
  double quantile(double fraction) {
    final position = fraction * (sorted.length - 1);
    final below = position.floor();
    final above = math.min(below + 1, sorted.length - 1);
    return sorted[below] + (sorted[above] - sorted[below]) * (position - below);
  }

  final (q1, median, q3) = (quantile(0.25), quantile(0.5), quantile(0.75));
  final reach = whiskerRange * (q3 - q1);
  final inside = [
    for (final value in sorted)
      if (value >= q1 - reach && value <= q3 + reach) value,
  ];
  return (
    low: inside.first,
    q1: q1,
    median: median,
    q3: q3,
    high: inside.last,
    outliers: [
      for (final value in sorted)
        if (value < q1 - reach || value > q3 + reach) value,
    ],
  );
}

/// A box per sample: from its first quartile to its third, cut at its
/// median, with whiskers out to the furthest values that are not too far,
/// and the others as points: how values spread, group by group.
///
/// ```dart
/// BoxPlotLayer(
///   key: 'weights',
///   x: [0, 1, 2],
///   samples: [weightsOfCats, weightsOfDogs, weightsOfRabbits],
///   color: Colors.teal,
/// )
/// ```
///
/// The pointer hits a box, or an outlier: its [ChartHit] has the [BoxStats]
/// of the box as item.
final class BoxPlotLayer extends ChartLayer {
  const BoxPlotLayer({
    required super.key,
    required this.x,
    required this.samples,
    required this.color,
    this.label,
    this.width = 0.6,
    this.whiskerRange = 1.5,
    this.horizontal = false,
  }) : givenStats = null;

  /// A box per entry of [stats], worked out by the caller: quartiles, ends
  /// of the whiskers and outliers as they must show.
  const BoxPlotLayer.fromStats({
    required super.key,
    required this.x,
    required List<BoxStats> stats,
    required this.color,
    this.label,
    this.width = 0.6,
    this.horizontal = false,
  })  : givenStats = stats,
        samples = const [],
        whiskerRange = 1.5;

  final List<BoxStats>? givenStats;

  /// Where each box is centered along x.
  final List<double> x;

  /// The values of each box, in any order.
  final List<List<double>> samples;

  /// Of the outline of the boxes, their whiskers and outliers; the boxes are
  /// filled with a lighter shade of it.
  final Color color;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// In data units across the boxes: along x.
  final double width;

  /// Whether the boxes lie along x, centered on their y, instead of
  /// standing along y.
  final bool horizontal;

  /// How far the whiskers may reach beyond the box, in times its height.
  final double whiskerRange;

  Object get medianKey => (key, #median);
  Object get whiskersKey => (key, #whiskers);
  Object get outliersKey => (key, #outliers);

  /// The stats of each box.
  List<BoxStats> get stats =>
      givenStats ??
      [
        for (final sample in samples)
          boxStatsOf(sample, whiskerRange: whiskerRange),
      ];

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (label: label, symbol: LegendSymbol.box, color: color),
        null => null,
      };

  @override
  Object? itemOfMark(Object markKey, int index) {
    final stats = this.stats;
    if (markKey == key) return stats[index];
    if (markKey != outliersKey) return null;
    // The outliers of each box follow those of the boxes before it.
    for (final box in stats) {
      if (index < box.outliers.length) return box;
      index -= box.outliers.length;
    }
    return null;
  }

  /// The points of the path of each whisker: its line and its cap, each
  /// followed by a gap.
  static const _pointsPerWhisker = 6;

  @override
  List<Mark> build() {
    final stats = this.stats;
    assert(x.length == stats.length, 'one x per sample');
    final half = width / 2;
    final corners = Float64List(stats.length * 4);
    final medians = Float64List(stats.length * 3 * 2);
    final whiskers = Float64List(stats.length * 2 * _pointsPerWhisker * 2);
    final outliers = <double>[];
    var (m, w) = (0, 0);
    for (final (i, box) in stats.indexed) {
      final center = x[i];
      corners.setAll(i * 4, [center - half, box.q1, center + half, box.q3]);
      for (final value in [
        center - half,
        box.median,
        center + half,
        box.median,
        double.nan,
        double.nan,
      ]) {
        medians[m++] = value;
      }
      for (final (from, to) in [(box.q3, box.high), (box.q1, box.low)]) {
        for (final value in [
          center,
          from,
          center,
          to,
          double.nan,
          double.nan,
          center - half / 2,
          to,
          center + half / 2,
          to,
          double.nan,
          double.nan,
        ]) {
          whiskers[w++] = value;
        }
      }
      for (final outlier in box.outliers) {
        outliers.addAll([center, outlier]);
      }
    }
    final outlierPositions = Float64List.fromList(outliers);
    if (horizontal) {
      for (final coordinates in [
        corners,
        medians,
        whiskers,
        outlierPositions
      ]) {
        for (var i = 0; i < coordinates.length; i += 2) {
          final first = coordinates[i];
          coordinates[i] = coordinates[i + 1];
          coordinates[i + 1] = first;
        }
      }
    }
    return [
      PathMark(
          key: whiskersKey, points: whiskers, color: color, strokeWidth: 1.5),
      RectsMark(
        key: key,
        corners: corners,
        color: Color.lerp(color, const Color(0xFFFFFFFF), 0.6)!,
        borderColor: color,
        borderWidth: 1.5,
      ),
      PathMark(key: medianKey, points: medians, color: color, strokeWidth: 2.5),
      PointsMark(
        key: outliersKey,
        positions: outlierPositions,
        color: color,
        radius: 3,
      ),
    ];
  }
}
