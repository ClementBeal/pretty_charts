import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';

/// A bar from [baseline] up to each `y[i]`, centered on `x[i]`.
///
/// In a `Polar`, each bar becomes a slice from the center: monthly data gives
/// a rose chart.
final class BarLayer extends ChartLayer {
  const BarLayer({
    required super.key,
    required this.x,
    required this.y,
    required this.color,
    this.label,
    this.width = 0.8,
    this.baseline = 0,
  });

  final List<double> x;
  final List<double> y;
  final Color color;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (label: label, symbol: LegendSymbol.box, color: color),
        null => null,
      };

  /// In data units along x: bars 1 apart with a width of 0.8 leave a gap of
  /// 0.2 between them.
  final double width;

  /// Where the bars start, in data units along y.
  final double baseline;

  @override
  List<Mark> build() {
    assert(x.length == y.length, 'x and y must have the same length');
    final corners = Float64List(x.length * 4);
    for (var i = 0; i < x.length; i++) {
      corners
        ..[i * 4] = x[i] - width / 2
        ..[i * 4 + 1] = baseline
        ..[i * 4 + 2] = x[i] + width / 2
        ..[i * 4 + 3] = y[i];
    }
    return [RectsMark(key: key, corners: corners, color: color)];
  }
}
