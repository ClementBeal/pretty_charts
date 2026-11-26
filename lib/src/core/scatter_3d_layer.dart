import 'dart:ui';

import 'core.dart';
import 'xyz_layer.dart';

/// A point at each (x, y, z), for a `Cartesian3D`.
///
/// The points come as three lists, or as [items] of any type: see
/// [XYZLayer]. In a `Cartesian`, the points are seen from above: a scatter
/// of their x and y.
final class Scatter3DLayer<T> extends XYZLayer<T> {
  const Scatter3DLayer({
    required super.key,
    required super.x,
    required super.y,
    required super.z,
    required this.color,
    this.colors,
    this.label,
    this.radius = 4,
    this.shadows = false,
  });

  const Scatter3DLayer.from(
    super.items, {
    required super.key,
    required super.x,
    required super.y,
    required super.z,
    required this.color,
    this.colors,
    this.label,
    this.radius = 4,
    this.shadows = false,
  }) : super.from();

  /// The color of every point when [colors] is null, and of the layer in a
  /// `ChartLegend`.
  final Color color;

  /// One color per point, or null when they all have [color]: points
  /// colored by their height with `ColorScale.viridis.at(…)`.
  final List<Color>? colors;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// In pixels, whatever the depth.
  final double radius;

  /// Whether each point casts a shadow on the walls behind the data: where
  /// it is along the two other axes, seen on each wall. They show the
  /// depth of the points, and their x and y, x and z, y and z, at a glance.
  final bool shadows;

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (
            label: label,
            symbol: LegendSymbol.point,
            color: color,
          ),
        null => null,
      };

  @override
  List<Mark> build() {
    assert(
      colors == null || colors!.length == length,
      'colors must have one color per point',
    );
    return [
      Points3DMark(
        key: key,
        positions: interleaved3DValues(),
        color: color,
        colors: colors,
        radius: radius,
        shadows: shadows,
      ),
    ];
  }
}
