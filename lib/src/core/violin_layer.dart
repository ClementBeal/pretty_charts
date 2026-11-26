import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'box_plot_layer.dart';
import 'core.dart';
import 'density_layer.dart';

/// A violin per sample: its density mirrored on both sides of its x, as
/// wide as how many of its values are around each y, with a line at its
/// median and a thicker one between its quartiles. How values spread, group
/// by group, showing what a box plot hides: two peaks, a long tail.
///
/// ```dart
/// ViolinLayer(
///   key: 'weights',
///   x: [0, 1, 2],
///   samples: [weightsOfCats, weightsOfDogs, weightsOfRabbits],
///   color: Colors.teal,
/// )
/// ```
///
/// Each violin is as wide as [width] where it is widest. Its density is
/// that of [kernelDensityOf], cut at the smallest and the largest values of
/// its sample.
///
/// The pointer hits a violin: its [ChartHit] has the [BoxStats] of its
/// sample as item.
final class ViolinLayer extends ChartLayer {
  const ViolinLayer({
    required super.key,
    required this.x,
    required this.samples,
    required this.color,
    this.label,
    this.width = 0.8,
    this.bandwidth,
    this.quartiles = true,
  });

  /// Where each violin is centered along x.
  final List<double> x;

  /// The values of each violin, in any order.
  final List<List<double>> samples;

  /// Of the outline of the violins and of their quartiles; they are filled
  /// with a lighter shade of it.
  final Color color;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// In data units along x.
  final double width;

  /// How wide the bell curve around each value is, in data units along y;
  /// by default, the bandwidth of Scott's rule for each sample.
  final double? bandwidth;

  /// Whether the median and the quartiles are drawn inside each violin.
  final bool quartiles;

  /// The key of the outlines of the violins: the violins themselves have
  /// [key].
  Object get outlineKey => (key, #outline);

  /// The key of the lines of the quartiles and medians.
  Object get quartilesKey => (key, #quartiles);

  /// The points along each side of a violin: every violin has as many, so
  /// that one moves into another point by point.
  static const _pointsPerSide = 64;

  /// The points of the path of each outline: around the violin, back to its
  /// first point, then a gap.
  static const _pointsPerOutline = _pointsPerSide * 2 + 2;

  /// The points of the path of the quartiles of each violin: across it at
  /// its median, along it between its quartiles, each followed by a gap.
  static const _pointsPerQuartiles = 6;

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (label: label, symbol: LegendSymbol.box, color: color),
        null => null,
      };

  @override
  Object? itemOfMark(Object markKey, int index) {
    final violin = switch (markKey) {
      _ when markKey == key => index,
      _ when markKey == outlineKey => index ~/ _pointsPerOutline,
      _ when markKey == quartilesKey => index ~/ _pointsPerQuartiles,
      _ => null,
    };
    return violin == null ? null : boxStatsOf(samples[violin]);
  }

  @override
  List<Mark> build() {
    assert(x.length == samples.length, 'one x per sample');
    final shapes = <Float64List>[];
    final outlines = <double>[];
    final lines = <double>[];
    for (final (i, sample) in samples.indexed) {
      final center = x[i];
      final (x: ys, :density) = kernelDensityOf(
        sample,
        bandwidth: bandwidth,
        points: _pointsPerSide,
        cut: 0,
      );
      // A sample without values: gaps, so that the paths of the violins
      // after it keep their places.
      if (ys.isEmpty) {
        shapes.add(Float64List(0));
        outlines.addAll(List.filled(_pointsPerOutline * 2, double.nan));
        lines.addAll(List.filled(_pointsPerQuartiles * 2, double.nan));
        continue;
      }
      final widest = density.fold(0.0, math.max);
      final halfWidth = [
        for (final value in density)
          widest > 0 ? value / widest * width / 2 : 0.0,
      ];
      final shape = Float64List(ys.length * 4);
      // Up the right side, then down the left one.
      for (var j = 0; j < ys.length; j++) {
        shape
          ..[j * 2] = center + halfWidth[j]
          ..[j * 2 + 1] = ys[j];
        final back = ys.length - 1 - j;
        shape
          ..[(ys.length + j) * 2] = center - halfWidth[back]
          ..[(ys.length + j) * 2 + 1] = ys[back];
      }
      shapes.add(shape);
      outlines.addAll([...shape, shape[0], shape[1], double.nan, double.nan]);

      final stats = boxStatsOf(sample);
      // The width of the violin at [y], between the points around it.
      double halfWidthAt(double y) {
        final step = (ys.last - ys.first) / (ys.length - 1);
        if (step <= 0) return halfWidth.first;
        final position = ((y - ys.first) / step).clamp(0.0, ys.length - 1.0);
        final below = position.floor();
        final above = math.min(below + 1, ys.length - 1);
        return halfWidth[below] +
            (halfWidth[above] - halfWidth[below]) * (position - below);
      }

      final median = halfWidthAt(stats.median);
      lines.addAll([
        center - median,
        stats.median,
        center + median,
        stats.median,
        double.nan,
        double.nan,
        center,
        stats.q1,
        center,
        stats.q3,
        double.nan,
        double.nan,
      ]);
    }
    return [
      ShapesMark(
        key: key,
        shapes: shapes,
        color: Color.lerp(color, const Color(0xFFFFFFFF), 0.6)!,
        strokeWidths: Float64List(shapes.length),
      ),
      PathMark(
        key: outlineKey,
        points: Float64List.fromList(outlines),
        color: color,
        strokeWidth: 1.5,
      ),
      if (quartiles)
        PathMark(
          key: quartilesKey,
          points: Float64List.fromList(lines),
          color: color,
          strokeWidth: 2.5,
        ),
    ];
  }
}
