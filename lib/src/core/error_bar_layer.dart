import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';
import 'xy_layer.dart';

/// A bar from y - error to y + error at each x, with a cap at each end: how
/// uncertain each value is.
///
/// The values come as lists, or as [items] of any type: see [XYLayer]. The
/// bars go well with a `ScatterLayer` or a `LineLayer` of the same x and y,
/// which shows the values themselves:
///
/// ```dart
/// layers: [
///   ErrorBarLayer(key: 'errors', x: x, y: means, error: deviations, ...),
///   ScatterLayer(key: 'means', x: x, y: means, ...),
/// ]
/// ```
///
/// The pointer hits an end of a bar: its [ChartHit] is there, with the item
/// of the bar.
final class ErrorBarLayer<T> extends XYLayer<T> {
  const ErrorBarLayer({
    required super.key,
    required super.x,
    required super.y,
    required List<double> error,
    required this.color,
    this.label,
    this.capWidth,
    this.strokeWidth = 1.5,
  })  : _errors = error,
        _errorOf = null;

  const ErrorBarLayer.from(
    super.items, {
    required super.key,
    required super.x,
    required super.y,
    required double Function(T item) error,
    required this.color,
    this.label,
    this.capWidth,
    this.strokeWidth = 1.5,
  })  : _errorOf = error,
        _errors = null,
        super.from();

  final List<double>? _errors;
  final double Function(T item)? _errorOf;

  final Color color;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// How wide the caps are, in data units along x; by default, a third of
  /// the smallest gap between two x.
  final double? capWidth;

  /// In pixels.
  final double strokeWidth;

  /// How far above and below y the bar [index] goes.
  double errorAt(int index) => switch (items) {
        final items? => _errorOf!(items[index]),
        null => _errors![index],
      };

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (label: label, symbol: LegendSymbol.line, color: color),
        null => null,
      };

  /// The points of the path of each bar: its bar, its two caps, each
  /// followed by a gap.
  static const _pointsPerBar = 9;

  @override
  Object? itemOfMark(Object markKey, int index) =>
      markKey == key ? itemAt(index ~/ _pointsPerBar) : null;

  double get _capWidth {
    if (capWidth case final width?) return width;
    final xs = [for (var i = 0; i < length; i++) xAt(i)]..sort();
    var gap = double.infinity;
    for (var i = 1; i < xs.length; i++) {
      if (xs[i] > xs[i - 1]) gap = math.min(gap, xs[i] - xs[i - 1]);
    }
    return gap.isFinite ? gap / 3 : 0;
  }

  @override
  List<Mark> build() {
    final halfCap = _capWidth / 2;
    final points = Float64List(length * _pointsPerBar * 2);
    var written = 0;
    void add(double x, double y) {
      points[written++] = x;
      points[written++] = y;
    }

    for (var i = 0; i < length; i++) {
      final (x, y, error) = (xAt(i), yAt(i), errorAt(i));
      final (low, high) = (y - error, y + error);
      add(x, low);
      add(x, high);
      add(double.nan, double.nan);
      for (final end in [low, high]) {
        add(x - halfCap, end);
        add(x + halfCap, end);
        add(double.nan, double.nan);
      }
    }
    return [
      PathMark(
        key: key,
        points: points,
        color: color,
        strokeWidth: strokeWidth,
      ),
    ];
  }
}
