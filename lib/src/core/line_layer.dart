import 'dart:ui';

import 'core.dart';
import 'xy_layer.dart';

/// A line through the points (x, y), in the order given.
///
/// The points come as two lists, or as [items] of any type: see [XYLayer].
final class LineLayer<T> extends XYLayer<T> {
  const LineLayer({
    required super.key,
    required super.x,
    required super.y,
    required this.color,
    this.label,
    this.strokeWidth = 2,
    this.dash,
  });

  const LineLayer.from(
    super.items, {
    required super.key,
    required super.x,
    required super.y,
    required this.color,
    this.label,
    this.strokeWidth = 2,
    this.dash,
  }) : super.from();

  final Color color;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// In pixels.
  final double strokeWidth;

  /// Lengths in pixels of the dashes and of the gaps after them, in turn;
  /// a solid line when null. See [PathMark.dash].
  final List<double>? dash;

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (label: label, symbol: LegendSymbol.line, color: color),
        null => null,
      };

  @override
  List<Mark> build() => [
        PathMark(
          key: key,
          points: interleavedValues(),
          color: color,
          strokeWidth: strokeWidth,
          dash: dash,
        ),
      ];
}
