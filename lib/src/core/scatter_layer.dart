import 'dart:ui';

import 'core.dart';
import 'xy_layer.dart';

/// A point at each (x, y).
///
/// The points come as two lists, or as [items] of any type: see [XYLayer].
final class ScatterLayer<T> extends XYLayer<T> {
  const ScatterLayer({
    required super.key,
    required super.x,
    required super.y,
    required this.color,
    this.label,
    this.radius = 4,
    this.shape = PointShape.circle,
  });

  const ScatterLayer.from(
    super.items, {
    required super.key,
    required super.x,
    required super.y,
    required this.color,
    this.label,
    this.radius = 4,
    this.shape = PointShape.circle,
  }) : super.from();

  final Color color;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// In pixels.
  final double radius;

  /// How each point is drawn.
  final PointShape shape;

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (
            label: label,
            symbol: LegendSymbol.point,
            color: color
          ),
        null => null,
      };

  @override
  List<Mark> build() => [
        PointsMark(
          key: key,
          positions: interleavedValues(),
          color: color,
          radius: radius,
          shape: shape,
        ),
      ];
}
