import 'dart:ui';

import 'core.dart';
import 'interleave.dart';

/// A line through the points (`x[i]`, `y[i]`), in the order given.
final class LineLayer extends ChartLayer {
  const LineLayer({
    required super.key,
    required this.x,
    required this.y,
    required this.color,
    this.label,
    this.strokeWidth = 2,
  });

  final List<double> x;
  final List<double> y;
  final Color color;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (label: label, symbol: LegendSymbol.line, color: color),
        null => null,
      };

  /// In pixels.
  final double strokeWidth;

  @override
  List<Mark> build() => [
        PathMark(
          key: key,
          points: interleave(x, y),
          color: color,
          strokeWidth: strokeWidth,
        ),
      ];
}
