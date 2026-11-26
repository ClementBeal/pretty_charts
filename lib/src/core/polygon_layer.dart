import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';
import 'xy_layer.dart';

/// A filled polygon through each (x, y), closed back to the first point: a
/// region of the plot, like a class of soil in a `Ternary`.
///
/// The corners come as two lists, or as [items] of any type: see [XYLayer].
/// Several regions are several layers, each with its key and color:
///
/// ```dart
/// for (final soil in soilClasses)
///   PolygonLayer.from(soil.corners, key: soil.name, label: soil.name,
///       x: (c) => c.clay, y: (c) => c.sand, color: soil.color),
/// ```
///
/// The pointer on the polygon points at all of it: the [ChartHit] is at its
/// middle, with the layer's key, and no item.
final class PolygonLayer<T> extends XYLayer<T> {
  const PolygonLayer({
    required super.key,
    required super.x,
    required super.y,
    required this.color,
    this.label,
    this.strokeWidth = 0,
  });

  const PolygonLayer.from(
    super.items, {
    required super.key,
    required super.x,
    required super.y,
    required this.color,
    this.label,
    this.strokeWidth = 0,
  }) : super.from();

  /// Fills the polygon, and draws its outline when [strokeWidth] is above 0.
  final Color color;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// The width of the outline, in pixels; none at 0.
  final double strokeWidth;

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (label: label, symbol: LegendSymbol.box, color: color),
        null => null,
      };

  /// The hit is the whole polygon, not one of its corners.
  @override
  T? itemAt(int index) => null;

  @override
  List<Mark> build() => [
        ShapesMark(
          key: key,
          shapes: [interleavedValues()],
          color: color,
          strokeWidths: Float64List.fromList([strokeWidth]),
        ),
      ];
}
