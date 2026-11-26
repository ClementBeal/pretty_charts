import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';
import 'xy_layer.dart';

/// The area between a line through each (x, y) and [baseline], filled: how
/// a quantity adds up over time.
///
/// The points come as two lists, or as [items] of any type: see [XYLayer].
/// They go from left to right. With a [lineColor], the line along the top
/// is drawn too, and its points can be pointed at.
///
/// Several areas on top of each other are a [StackedAreaLayer].
final class AreaLayer<T> extends XYLayer<T> {
  const AreaLayer({
    required super.key,
    required super.x,
    required super.y,
    required this.color,
    this.label,
    this.baseline = 0,
    this.lineColor,
    this.lineWidth = 2,
  });

  const AreaLayer.from(
    super.items, {
    required super.key,
    required super.x,
    required super.y,
    required this.color,
    this.label,
    this.baseline = 0,
    this.lineColor,
    this.lineWidth = 2,
  }) : super.from();

  /// Fills the area.
  final Color color;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// Where the area starts, in data units along y.
  final double baseline;

  /// The color of the line along the top, or null for none.
  final Color? lineColor;

  /// In pixels.
  final double lineWidth;

  /// The key of the line along the top.
  Object get lineKey => (key, #line);

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (label: label, symbol: LegendSymbol.box, color: color),
        null => null,
      };

  /// The area is hit as a whole; the points of its line, one by one.
  @override
  Object? itemOfMark(Object markKey, int index) =>
      markKey == lineKey ? itemAt(index) : null;

  @override
  List<Mark> build() {
    final top = interleavedValues();
    final bottom = Float64List(top.length);
    for (var i = 0; i < length; i++) {
      bottom[i * 2] = top[i * 2];
      bottom[i * 2 + 1] = baseline;
    }
    return [
      ShapesMark(
        key: key,
        shapes: [areaBetween(top, bottom)],
        color: color,
        strokeWidths: Float64List(1),
      ),
      if (lineColor case final lineColor?)
        PathMark(
          key: lineKey,
          points: top,
          color: lineColor,
          strokeWidth: lineWidth,
        ),
    ];
  }
}

/// A series of a [StackedAreaLayer]: its name, its color, and its value at
/// each x of the layer.
typedef AreaSeries = ({String label, Color color, List<double> y});

/// Areas on top of each other, one per series: each one starts where the
/// one below ends, so that the top of the last one is their total.
///
/// With [normalized], each x adds up to 100: the areas show the share of
/// each series in the total.
///
/// ```dart
/// StackedAreaLayer(
///   key: 'energy',
///   x: [2000, 2010, 2020],
///   series: [
///     (label: 'Coal', color: Colors.brown, y: [40, 38, 30]),
///     (label: 'Solar', color: Colors.amber, y: [0, 2, 10]),
///   ],
/// )
/// ```
///
/// Each area is hit as a whole: its [ChartHit] has the label of its series
/// as item.
final class StackedAreaLayer extends ChartLayer {
  const StackedAreaLayer({
    required super.key,
    required this.x,
    required this.series,
    this.normalized = false,
  });

  /// From left to right.
  final List<double> x;

  /// From the bottom one to the top one.
  final List<AreaSeries> series;

  /// Whether the series add up to 100 at each x.
  final bool normalized;

  /// The key of the area of [series].
  Object keyOf(AreaSeries series) => (key, series.label);

  @override
  List<LegendEntry> get legendEntries => [
        // From the top one, as they are stacked.
        for (final series in series.reversed)
          (label: series.label, symbol: LegendSymbol.box, color: series.color),
      ];

  @override
  Object? itemOfMark(Object markKey, int index) => [
        for (final series in series)
          if (keyOf(series) == markKey) series.label,
      ].firstOrNull;

  @override
  List<Mark> build() {
    assert(
      series.every((series) => series.y.length == x.length),
      'each series must have one y per x',
    );
    final totals = [
      for (var i = 0; i < x.length; i++)
        series.fold(0.0, (sum, series) => sum + series.y[i]),
    ];
    // The top of the areas so far, at each x.
    var bottom = Float64List(x.length * 2);
    for (var i = 0; i < x.length; i++) {
      bottom[i * 2] = x[i];
    }
    final marks = <Mark>[];
    for (final series in series) {
      final top = Float64List(x.length * 2);
      for (var i = 0; i < x.length; i++) {
        final value = normalized
            ? (totals[i] == 0 ? 0 : series.y[i] / totals[i] * 100)
            : series.y[i];
        top
          ..[i * 2] = x[i]
          ..[i * 2 + 1] = bottom[i * 2 + 1] + value;
      }
      marks.add(
        ShapesMark(
          key: keyOf(series),
          shapes: [areaBetween(top, bottom)],
          color: series.color,
          strokeWidths: Float64List(1),
        ),
      );
      bottom = top;
    }
    return marks;
  }
}

/// The shape between [top] and [bottom], two lines with the same number of
/// points (`x0, y0, x1, y1, …`) from left to right, as a [ShapesMark] holds
/// it: along [top], then back along [bottom].
Float64List areaBetween(Float64List top, Float64List bottom) {
  final count = top.length ~/ 2;
  final shape = Float64List(count * 4)..setAll(0, top);
  for (var i = 0; i < count; i++) {
    final from = count - 1 - i;
    shape
      ..[(count + i) * 2] = bottom[from * 2]
      ..[(count + i) * 2 + 1] = bottom[from * 2 + 1];
  }
  return shape;
}
