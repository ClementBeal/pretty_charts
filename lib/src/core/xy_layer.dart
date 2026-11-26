import 'dart:typed_data';

import 'core.dart';
import 'time_scale.dart';

/// A layer with an x and a y for each item, like [LineLayer] and
/// [ScatterLayer]. Its data comes in one of two ways:
/// - two lists of numbers, `x` and `y`;
/// - a list of [items] of any type, with functions that read the x and the y
///   of an item, as a number or a [DateTime]. A tooltip then gets the item
///   back: see [ChartHit.item].
///
/// ```dart
/// LineLayer(key: 'speed', x: [0, 1, 2], y: [10, 12, 9], ...)
/// LineLayer.from(measures, key: 'speed', x: (m) => m.time, y: (m) => m.speed, ...)
/// ```
abstract class XYLayer<T> extends ChartLayer {
  const XYLayer({
    required super.key,
    required List<double> x,
    required List<double> y,
  })  : _xs = x,
        _ys = y,
        items = null,
        _xOf = null,
        _yOf = null;

  const XYLayer.from(
    List<T> this.items, {
    required super.key,
    required Object Function(T item) x,
    required Object Function(T item) y,
  })  : _xOf = x,
        _yOf = y,
        _xs = null,
        _ys = null;

  /// The objects the data comes from, or null when it comes as two lists.
  final List<T>? items;

  final List<double>? _xs;
  final List<double>? _ys;
  final Object Function(T item)? _xOf;
  final Object Function(T item)? _yOf;

  int get length => items?.length ?? _xs!.length;

  double xAt(int index) => switch (items) {
        final items? => chartValueOf(_xOf!(items[index])),
        null => _xs![index],
      };

  double yAt(int index) => switch (items) {
        final items? => chartValueOf(_yOf!(items[index])),
        null => _ys![index],
      };

  /// Every x and y, interleaved: `x0, y0, x1, y1, …`, like marks hold them.
  Float64List interleavedValues() {
    assert(
      items != null || _xs!.length == _ys!.length,
      'x and y must have the same length',
    );
    final values = Float64List(length * 2);
    for (var i = 0; i < length; i++) {
      values[i * 2] = xAt(i);
      values[i * 2 + 1] = yAt(i);
    }
    return values;
  }

  @override
  T? itemAt(int index) => items?[index];
}

/// [value] as a number marks can hold: a number as it is, a [DateTime] as
/// its value on a [TimeScale].
double chartValueOf(Object value) => switch (value) {
      num() => value.toDouble(),
      DateTime() => TimeScale.valueOf(value),
      _ => throw ArgumentError.value(
          value,
          'value',
          'A chart value must be a number or a DateTime',
        ),
    };
