import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';

/// Writes the label of a stage of a funnel from its [name], its [value] and
/// its [share] of the first stage, between 0 and 1.
typedef FunnelLabelFormat = String Function(
  String name,
  double value,
  double share,
);

/// Stages one under the other, each a bar centered on 0 as wide as its
/// value, joined by a lighter band to the next one: how many visitors of a
/// site go on to each step until they buy.
///
/// The first stage is at the top. Stage i of n stands at n - 1 - i along y,
/// the place of its name in [categories], which go from the bottom: a
/// `CategoryScale` of them writes the names along y.
///
/// ```dart
/// final funnel = FunnelLayer(key: 'sales',
///     values: [1200, 640, 210, 95],
///     names: ['Visits', 'Carts', 'Checkouts', 'Purchases'],
///     colors: [Colors.indigo]);
/// Chart(
///   coord: Cartesian(x: LinearScale.auto(), y: CategoryScale(funnel.categories)),
///   axes: [CartesianAxis.left()],
///   layers: [funnel],
/// )
/// ```
///
/// The pointer hits a stage: the [ChartHit] has its index, and its item
/// when the stages come from items. The name of a stage is what it is: when
/// the data changes, each stage moves to the stage of the same name.
final class FunnelLayer<T> extends ChartLayer {
  const FunnelLayer({
    required super.key,
    required List<double> values,
    required List<String> names,
    required List<Color> colors,
    this.height = 0.7,
    this.label = writeValueAndShare,
    this.labelColor = const Color(0xFFFFFFFF),
    this.labelFontSize = 12,
  })  : items = null,
        _values = values,
        _names = names,
        _colors = colors,
        _valueOf = null,
        _nameOf = null,
        _colorOf = null;

  const FunnelLayer.from(
    List<T> this.items, {
    required super.key,
    required num Function(T item) value,
    required String Function(T item) name,
    required Color Function(T item) color,
    this.height = 0.7,
    this.label = writeValueAndShare,
    this.labelColor = const Color(0xFFFFFFFF),
    this.labelFontSize = 12,
  })  : _valueOf = value,
        _nameOf = name,
        _colorOf = color,
        _values = null,
        _names = null,
        _colors = null;

  /// The objects the stages come from, or null when they come as lists.
  final List<T>? items;

  final List<double>? _values;
  final List<String>? _names;
  final List<Color>? _colors;
  final num Function(T item)? _valueOf;
  final String Function(T item)? _nameOf;
  final Color Function(T item)? _colorOf;

  /// The height of each bar, in data units along y: bars 1 apart with a
  /// height of 0.7 leave 0.3 for the bands between them.
  final double height;

  /// Writes a text in the middle of each bar; none when null. A text wider
  /// than its bar is left out. By default, the value and its share of the
  /// first stage.
  final FunnelLabelFormat? label;

  final Color labelColor;

  /// In pixels.
  final double labelFontSize;

  /// What [label] writes by default: the value, then its share of the first
  /// stage in percents.
  static String writeValueAndShare(String name, double value, double share) =>
      '${value.round()} · ${(share * 100).round()} %';

  /// The key of the bands between the bars: the bars themselves have [key].
  Object get bandsKey => (key, #bands);

  /// The key of the texts of the bars.
  Object get labelsKey => (key, #labels);

  int get length => items?.length ?? _values!.length;

  /// A value negative or missing has no bar.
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

  /// With fewer colors than stages, the last one goes on.
  Color colorAt(int index) => switch (items) {
        final items? => _colorOf!(items[index]),
        null => _colors![math.min(index, _colors.length - 1)],
      };

  /// The names of the stages from the bottom one, at their places along y:
  /// the categories of a `CategoryScale` that writes them.
  List<String> get categories => [
        for (var i = length - 1; i >= 0; i--) nameAt(i),
      ];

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
      items != null || (_names!.length == length && _colors!.isNotEmpty),
      'values and names must have the same length, with at least a color',
    );
    final values = [for (var i = 0; i < length; i++) valueAt(i)];
    final names = [for (var i = 0; i < length; i++) nameAt(i)];
    final colors = [for (var i = 0; i < length; i++) colorAt(i)];
    final first = values.firstOrNull ?? 0;
    final half = height / 2;

    final corners = Float64List(length * 4);
    for (var i = 0; i < length; i++) {
      final y = (length - 1 - i).toDouble();
      corners
          .setAll(i * 4, [-values[i] / 2, y - half, values[i] / 2, y + half]);
    }
    // From the bottom of each bar to the top of the next one, its top from
    // left to right, then its bottom back.
    final bands = [
      for (var i = 0; i + 1 < length; i++)
        Float64List.fromList([
          corners[i * 4], corners[i * 4 + 1], //
          corners[i * 4 + 2], corners[i * 4 + 1],
          corners[(i + 1) * 4 + 2], corners[(i + 1) * 4 + 3],
          corners[(i + 1) * 4], corners[(i + 1) * 4 + 3],
        ]),
    ];

    return [
      ShapesMark(
        key: bandsKey,
        shapes: bands,
        color: colors.firstOrNull ?? const Color(0x00000000),
        colors: [
          for (var i = 0; i + 1 < length; i++)
            Color.lerp(colors[i + 1], const Color(0xFFFFFFFF), 0.6)!,
        ],
        strokeWidths: Float64List(bands.length),
      ),
      RectsMark(
        key: key,
        corners: corners,
        // What stands for the whole funnel: the color of its first stage.
        color: colors.firstOrNull ?? const Color(0x00000000),
        colors: colors,
        itemKeys: names,
      ),
      if (label case final label?)
        TextMark(
          key: labelsKey,
          positions: Float64List.fromList([
            for (var i = 0; i < length; i++) ...[
              0,
              (length - 1 - i).toDouble()
            ],
          ]),
          texts: [
            for (var i = 0; i < length; i++)
              label(names[i], values[i], first > 0 ? values[i] / first : 0),
          ],
          color: labelColor,
          fontSize: labelFontSize,
          itemKeys: names,
          bounds: corners,
        ),
    ];
  }
}
