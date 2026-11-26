import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';
import 'xy_layer.dart';

/// A disc at each (x, y), its area proportional to its size: a bubble twice
/// as big stands for twice as much.
///
/// The bubbles come as three lists, or as [items] of any type: see
/// [XYLayer].
///
/// ```dart
/// BubbleLayer(key: 'cities', x: gdp, y: lifeExpectancy, size: population, ...)
/// BubbleLayer.from(countries, key: 'countries', x: (c) => c.gdp,
///     y: (c) => c.lifeExpectancy, size: (c) => c.population, ...)
/// ```
final class BubbleLayer<T> extends XYLayer<T> {
  const BubbleLayer({
    required super.key,
    required super.x,
    required super.y,
    required List<double> size,
    required this.color,
    this.label,
    this.maxRadius = 30,
    this.maxSize,
  })  : _sizes = size,
        _sizeOf = null;

  const BubbleLayer.from(
    super.items, {
    required super.key,
    required super.x,
    required super.y,
    required num Function(T item) size,
    required this.color,
    this.label,
    this.maxRadius = 30,
    this.maxSize,
  })  : _sizeOf = size,
        _sizes = null,
        super.from();

  final List<double>? _sizes;
  final num Function(T item)? _sizeOf;

  /// Bubbles overlap: a translucent color shows those underneath.
  final Color color;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// The radius of a bubble of [maxSize], in pixels.
  final double maxRadius;

  /// The size drawn with [maxRadius]; the largest size of the layer when
  /// null. Layers whose bubbles must compare give the same one: otherwise
  /// the largest bubble of each layer has the same radius.
  final double? maxSize;

  double sizeAt(int index) => switch (items) {
        final items? => _sizeOf!(items[index]).toDouble(),
        null => _sizes![index],
      };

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
  List<Mark> build() {
    assert(
      items != null || _sizes!.length == length,
      'size must have as many values as x and y',
    );
    final sizes = [for (var i = 0; i < length; i++) sizeAt(i)];
    final largest = maxSize ??
        sizes.where((size) => size.isFinite).fold<double>(0, math.max);
    final radii = Float64List(length);
    for (var i = 0; i < length; i++) {
      // A size of 0, negative or missing has no area: no bubble.
      final ratio = largest > 0 && sizes[i] > 0 ? sizes[i] / largest : 0.0;
      radii[i] = maxRadius * math.sqrt(ratio);
    }
    return [
      PointsMark(
        key: key,
        positions: interleavedValues(),
        color: color,
        radii: radii,
      ),
    ];
  }
}
