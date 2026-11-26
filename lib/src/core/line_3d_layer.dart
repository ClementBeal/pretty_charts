import 'dart:ui';

import 'core.dart';
import 'xyz_layer.dart';

/// A line through the points (x, y, z), in the order given, for a
/// `Cartesian3D`: a path in space.
///
/// The points come as three lists, or as [items] of any type: see
/// [XYZLayer]. In a `Cartesian`, the line is seen from above: a line through
/// their x and y.
final class Line3DLayer<T> extends XYZLayer<T> {
  const Line3DLayer({
    required super.key,
    required super.x,
    required super.y,
    required super.z,
    required this.color,
    this.label,
    this.strokeWidth = 2,
    this.shadows = false,
  });

  const Line3DLayer.from(
    super.items, {
    required super.key,
    required super.x,
    required super.y,
    required super.z,
    required this.color,
    this.label,
    this.strokeWidth = 2,
    this.shadows = false,
  }) : super.from();

  final Color color;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// In pixels.
  final double strokeWidth;

  /// Whether the line casts a shadow on the walls behind the data: the line
  /// seen along each axis.
  final bool shadows;

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (label: label, symbol: LegendSymbol.line, color: color),
        null => null,
      };

  @override
  List<Mark> build() => [
        Path3DMark(
          key: key,
          points: interleaved3DValues(),
          color: color,
          strokeWidth: strokeWidth,
          shadows: shadows,
        ),
      ];
}
