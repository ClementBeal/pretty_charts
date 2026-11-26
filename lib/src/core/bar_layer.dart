import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';
import 'xy_layer.dart';

/// A bar from [baseline] up to each y, centered on its x.
///
/// The bars come as two lists, or as [items] of any type: see [XYLayer]. In a
/// `Polar`, each bar becomes a slice from the center: monthly data gives a
/// rose chart.
final class BarLayer<T> extends XYLayer<T> {
  const BarLayer({
    required super.key,
    required super.x,
    required super.y,
    required this.color,
    this.label,
    this.width = 0.8,
    this.baseline = 0,
  });

  const BarLayer.from(
    super.items, {
    required super.key,
    required super.x,
    required super.y,
    required this.color,
    this.label,
    this.width = 0.8,
    this.baseline = 0,
  }) : super.from();

  final Color color;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// In data units along x: bars 1 apart with a width of 0.8 leave a gap of
  /// 0.2 between them.
  final double width;

  /// Where the bars start, in data units along y. On a log scale, which
  /// cannot show 0, it must be above 0.
  final double baseline;

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (label: label, symbol: LegendSymbol.box, color: color),
        null => null,
      };

  @override
  List<Mark> build() {
    final corners = Float64List(length * 4);
    for (var i = 0; i < length; i++) {
      final x = xAt(i);
      corners
        ..[i * 4] = x - width / 2
        ..[i * 4 + 1] = baseline
        ..[i * 4 + 2] = x + width / 2
        ..[i * 4 + 3] = yAt(i);
    }
    return [RectsMark(key: key, corners: corners, color: color)];
  }
}
