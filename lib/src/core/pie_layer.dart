import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';

/// Writes the label of a slice from its [name], its [value] and its [share]
/// of the total, between 0 and 1.
typedef PieLabelFormat = String Function(
  String name,
  double value,
  double share,
);

/// Slices of a whole, one per value, each as wide as its share of the total.
///
/// The slices go along x from 0 to 1, and along y from [hole] to 1. In a
/// `Polar` with both scales from 0 to 1, x goes around the circle: they make
/// a pie, or a donut with a [hole]. In a `Cartesian`, they make a stacked
/// bar of 100 %, which rolls up into the pie when the chart morphs.
///
/// The slices come as lists, or as [items] of any type:
///
/// ```dart
/// Chart(
///   coord: Polar(angle: LinearScale(0, 1), radius: LinearScale(0, 1)),
///   layers: [
///     PieLayer.from(expenses, key: 'budget', value: (e) => e.amount,
///         name: (e) => e.category, color: (e) => e.color, hole: 0.5,
///         label: (name, value, share) => '${(share * 100).round()} %'),
///   ],
/// )
/// ```
///
/// Each slice has its line in a `ChartLegend`. The pointer hits a slice: the
/// [ChartHit] has its index, and its item when the slices come from items.
///
/// The name of a slice is what it is: when the data changes, each slice
/// moves to the slice of the same name, a new one growing between its
/// neighbors and one that leaves shrinking there.
final class PieLayer<T> extends ChartLayer {
  const PieLayer({
    required super.key,
    required List<double> values,
    required List<String> names,
    required List<Color> colors,
    this.hole = 0,
    this.label,
    this.labelColor = const Color(0xFF212121),
    this.labelFontSize = 12,
    this.pulledOut = const {},
    this.pullDistance = 12,
  })  : items = null,
        _values = values,
        _names = names,
        _colors = colors,
        _valueOf = null,
        _nameOf = null,
        _colorOf = null;

  const PieLayer.from(
    List<T> this.items, {
    required super.key,
    required num Function(T item) value,
    required String Function(T item) name,
    required Color Function(T item) color,
    this.hole = 0,
    this.label,
    this.labelColor = const Color(0xFF212121),
    this.labelFontSize = 12,
    this.pulledOut = const {},
    this.pullDistance = 12,
  })  : _valueOf = value,
        _nameOf = name,
        _colorOf = color,
        _values = null,
        _names = null,
        _colors = null;

  /// The objects the slices come from, or null when they come as lists.
  final List<T>? items;

  final List<double>? _values;
  final List<String>? _names;
  final List<Color>? _colors;
  final num Function(T item)? _valueOf;
  final String Function(T item)? _nameOf;
  final Color Function(T item)? _colorOf;

  /// Where the slices start along y, between 0 and 1: in a `Polar`, the
  /// part of the radius left empty in the middle. 0 makes a pie, 0.5 a
  /// donut half as thick as the pie.
  final double hole;

  /// Writes a text in the middle of each slice that is not empty; none when
  /// null. A text wider than its slice is left out.
  final PieLabelFormat? label;

  final Color labelColor;

  /// In pixels.
  final double labelFontSize;

  /// The names of the slices pulled out of the pie, [pullDistance] pixels
  /// along their middle: the slices the user picked. In a `Cartesian`,
  /// they are lifted out of the stacked bar.
  ///
  /// A pulled out slice goes beyond the circle: a `Polar` radius scale
  /// going a little further than 1, `LinearScale(0, 1.1)`, leaves it room.
  final Set<String> pulledOut;

  /// In pixels.
  final double pullDistance;

  int get length => items?.length ?? _values!.length;

  /// A value of 0, negative or missing takes no room: its slice is empty.
  double valueAt(int index) {
    final value = switch (items) {
      final items? => _valueOf!(items[index]).toDouble(),
      null => _values![index],
    };
    return value.isFinite ? math.max(0, value) : 0;
  }

  String nameAt(int index) => switch (items) {
        final items? => _nameOf!(items[index]),
        null => _names![index],
      };

  Color colorAt(int index) => switch (items) {
        final items? => _colorOf!(items[index]),
        null => _colors![index],
      };

  /// The key of the texts of the slices: the slices themselves have [key].
  Object get labelsKey => (key, #labels);

  @override
  List<LegendEntry> get legendEntries => [
        for (var i = 0; i < length; i++)
          (label: nameAt(i), symbol: LegendSymbol.box, color: colorAt(i)),
      ];

  @override
  T? itemAt(int index) => items?[index];

  @override
  List<Mark> build() {
    assert(
      items != null || (_names!.length == length && _colors!.length == length),
      'values, names and colors must have the same length',
    );
    final values = [for (var i = 0; i < length; i++) valueAt(i)];
    final total = values.fold(0.0, (sum, value) => sum + value);
    final colors = [for (var i = 0; i < length; i++) colorAt(i)];
    final names = [for (var i = 0; i < length; i++) nameAt(i)];

    final corners = Float64List(length * 4);
    var start = 0.0;
    for (var i = 0; i < length; i++) {
      final share = total > 0 ? values[i] / total : 0.0;
      corners
        ..[i * 4] = start
        ..[i * 4 + 1] = hole
        ..[i * 4 + 2] = start + share
        ..[i * 4 + 3] = 1;
      start += share;
    }

    return [
      RectsMark(
        key: key,
        corners: corners,
        // What stands for the whole pie: the color of its first slice.
        color: colors.firstOrNull ?? const Color(0x00000000),
        colors: colors,
        // A slice moves to the slice of the same name, whatever comes in or
        // leaves.
        itemKeys: names,
        pulls: Float64List.fromList([
          for (final name in names) pulledOut.contains(name) ? pullDistance : 0,
        ]),
      ),
      if (label case final label?)
        TextMark(
          key: labelsKey,
          positions: Float64List.fromList([
            for (var i = 0; i < length; i++)
              if (values[i] > 0) ...[
                (corners[i * 4] + corners[i * 4 + 2]) / 2,
                (hole + 1) / 2,
              ],
          ]),
          texts: [
            for (var i = 0; i < length; i++)
              if (values[i] > 0) label(nameAt(i), values[i], values[i] / total),
          ],
          color: labelColor,
          fontSize: labelFontSize,
          itemKeys: [
            for (var i = 0; i < length; i++)
              if (values[i] > 0) names[i],
          ],
          bounds: Float64List.fromList([
            for (var i = 0; i < length; i++)
              if (values[i] > 0) ...corners.sublist(i * 4, i * 4 + 4),
          ]),
        ),
    ];
  }
}
