import 'dart:ui';

import 'core.dart';
import 'interleave.dart';

/// A point at each (`x[i]`, `y[i]`).
final class ScatterLayer extends ChartLayer {
  const ScatterLayer({
    required super.key,
    required this.x,
    required this.y,
    required this.color,
    this.label,
    this.radius = 4,
  });

  final List<double> x;
  final List<double> y;
  final Color color;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (
            label: label,
            symbol: LegendSymbol.point,
            color: color
          ),
        null => null,
      };

  /// In pixels.
  final double radius;

  @override
  List<Mark> build() => [
        PointsMark(
          key: key,
          positions: interleave(x, y),
          color: color,
          radius: radius,
        ),
      ];
}
