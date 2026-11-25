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
    this.radius = 4,
  });

  final List<double> x;
  final List<double> y;
  final Color color;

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
