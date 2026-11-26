import 'dart:typed_data';

import 'xy_layer.dart';

/// A layer with an x, a y and a z for each item, like [Scatter3DLayer] and
/// [Line3DLayer]. Its data comes as three lists of numbers, or as [items] of
/// any type with functions that read their x, y and z: see [XYLayer].
///
/// ```dart
/// Scatter3DLayer(key: 'stars', x: [0, 1], y: [2, 3], z: [4, 5], ...)
/// Scatter3DLayer.from(stars, key: 'stars', x: (s) => s.x, y: (s) => s.y,
///     z: (s) => s.z, ...)
/// ```
abstract class XYZLayer<T> extends XYLayer<T> {
  const XYZLayer({
    required super.key,
    required super.x,
    required super.y,
    required List<double> z,
  })  : _zs = z,
        _zOf = null;

  const XYZLayer.from(
    super.items, {
    required super.key,
    required super.x,
    required super.y,
    required Object Function(T item) z,
  })  : _zOf = z,
        _zs = null,
        super.from();

  final List<double>? _zs;
  final Object Function(T item)? _zOf;

  double zAt(int index) => switch (items) {
        final items? => chartValueOf(_zOf!(items[index])),
        null => _zs![index],
      };

  /// Every x, y and z, interleaved: `x0, y0, z0, x1, y1, z1, …`, like 3D
  /// marks hold them.
  Float64List interleaved3DValues() {
    assert(
      items != null || length == _zs!.length,
      'x, y and z must have the same length',
    );
    final values = Float64List(length * 3);
    for (var i = 0; i < length; i++) {
      values[i * 3] = xAt(i);
      values[i * 3 + 1] = yAt(i);
      values[i * 3 + 2] = zAt(i);
    }
    return values;
  }
}
