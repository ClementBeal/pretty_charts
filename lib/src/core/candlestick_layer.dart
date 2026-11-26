import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';
import 'xy_layer.dart';

/// The prices of a period: where they opened and closed, and how high and
/// low they went in between.
typedef Ohlc = ({double open, double high, double low, double close});

/// How a [CandlestickLayer] draws each period.
enum CandlestickStyle {
  /// A body from the open to the close, with a wick from the low to the
  /// high through it.
  candle,

  /// A line from the low to the high, with a tick on its left at the open
  /// and one on its right at the close: an OHLC bar.
  ohlc,
}

/// The prices of a stock, period by period: a candle per period, its body
/// from the price it opened at to the one it closed at, its wick from the
/// lowest price to the highest. A period that closed higher than it opened
/// is in [risingColor], one that closed lower in [fallingColor].
///
/// The periods come as lists, or as [items] of any type, with dates or
/// numbers along x:
///
/// ```dart
/// Chart(
///   coord: Cartesian(x: TimeScale.auto(), y: LinearScale.auto()),
///   axes: [CartesianAxis.bottom(), CartesianAxis.left(grid: true)],
///   layers: [
///     CandlestickLayer.from(days, key: 'ACME', x: (day) => day.date,
///         open: (day) => day.open, high: (day) => day.high,
///         low: (day) => day.low, close: (day) => day.close),
///   ],
/// )
/// ```
///
/// The pointer hits a candle: its [ChartHit] has its item, or its [Ohlc]
/// when the periods come as lists.
final class CandlestickLayer<T> extends ChartLayer {
  const CandlestickLayer({
    required super.key,
    required List<double> x,
    required List<double> open,
    required List<double> high,
    required List<double> low,
    required List<double> close,
    this.style = CandlestickStyle.candle,
    this.risingColor = const Color(0xFF26A69A),
    this.fallingColor = const Color(0xFFEF5350),
    this.width,
    this.label,
  })  : items = null,
        _x = x,
        _open = open,
        _high = high,
        _low = low,
        _close = close,
        _xOf = null,
        _openOf = null,
        _highOf = null,
        _lowOf = null,
        _closeOf = null;

  const CandlestickLayer.from(
    List<T> this.items, {
    required super.key,
    required Object Function(T item) x,
    required num Function(T item) open,
    required num Function(T item) high,
    required num Function(T item) low,
    required num Function(T item) close,
    this.style = CandlestickStyle.candle,
    this.risingColor = const Color(0xFF26A69A),
    this.fallingColor = const Color(0xFFEF5350),
    this.width,
    this.label,
  })  : _xOf = x,
        _openOf = open,
        _highOf = high,
        _lowOf = low,
        _closeOf = close,
        _x = null,
        _open = null,
        _high = null,
        _low = null,
        _close = null;

  /// The objects the periods come from, or null when they come as lists.
  final List<T>? items;

  final List<double>? _x;
  final List<double>? _open;
  final List<double>? _high;
  final List<double>? _low;
  final List<double>? _close;
  final Object Function(T item)? _xOf;
  final num Function(T item)? _openOf;
  final num Function(T item)? _highOf;
  final num Function(T item)? _lowOf;
  final num Function(T item)? _closeOf;

  final CandlestickStyle style;

  /// Of the periods that closed at or above the price they opened at.
  final Color risingColor;

  /// Of the periods that closed below the price they opened at.
  final Color fallingColor;

  /// How wide the candles are, in data units along x (milliseconds along
  /// a `TimeScale`); by default, 70 % of the smallest gap between two x.
  final double? width;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  int get length => items?.length ?? _x!.length;

  double xAt(int index) => switch (items) {
        final items? => chartValueOf(_xOf!(items[index])),
        null => _x![index],
      };

  /// The prices of the period [index].
  Ohlc ohlcAt(int index) => switch (items) {
        final items? => (
            open: _openOf!(items[index]).toDouble(),
            high: _highOf!(items[index]).toDouble(),
            low: _lowOf!(items[index]).toDouble(),
            close: _closeOf!(items[index]).toDouble(),
          ),
        null => (
            open: _open![index],
            high: _high![index],
            low: _low![index],
            close: _close![index],
          ),
      };

  bool _risesAt(int index) {
    final (:open, :close, high: _, low: _) = ohlcAt(index);
    return close >= open;
  }

  /// The key of the wicks, or of the OHLC bars, of the rising periods.
  Object get risingKey => (key, #rising);

  /// The key of the wicks, or of the OHLC bars, of the falling periods.
  Object get fallingKey => (key, #falling);

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (
            label: label,
            symbol: LegendSymbol.box,
            color: risingColor,
          ),
        null => null,
      };

  /// The points of the path of a period: its wick, or its line and its two
  /// ticks, each followed by a gap.
  int get _pointsPerPeriod => style == CandlestickStyle.candle ? 3 : 9;

  @override
  Object? itemOfMark(Object markKey, int index) {
    final int period;
    if (markKey == key) {
      period = index;
    } else if (markKey == risingKey || markKey == fallingKey) {
      final rising = markKey == risingKey;
      period = [
        for (var i = 0; i < length; i++)
          if (_risesAt(i) == rising) i,
      ][index ~/ _pointsPerPeriod];
    } else {
      return null;
    }
    return items?[period] ?? ohlcAt(period);
  }

  double get _width {
    if (width case final width?) return width;
    final xs = [for (var i = 0; i < length; i++) xAt(i)]..sort();
    var gap = double.infinity;
    for (var i = 1; i < xs.length; i++) {
      if (xs[i] > xs[i - 1]) gap = math.min(gap, xs[i] - xs[i - 1]);
    }
    return gap.isFinite ? gap * 0.7 : 1;
  }

  @override
  List<Mark> build() {
    assert(
      items != null ||
          [_open, _high, _low, _close].every((list) => list!.length == length),
      'x, open, high, low and close must have the same length',
    );
    final half = _width / 2;
    final rising = <double>[];
    final falling = <double>[];
    final corners =
        Float64List(style == CandlestickStyle.candle ? length * 4 : 0);
    final colors = <Color>[];
    for (var i = 0; i < length; i++) {
      final x = xAt(i);
      final (:open, :high, :low, :close) = ohlcAt(i);
      final path = close >= open ? rising : falling;
      path.addAll([x, low, x, high, double.nan, double.nan]);
      switch (style) {
        case CandlestickStyle.candle:
          corners.setAll(i * 4, [x - half, open, x + half, close]);
          colors.add(close >= open ? risingColor : fallingColor);
        case CandlestickStyle.ohlc:
          path.addAll([
            x - half,
            open,
            x,
            open,
            double.nan,
            double.nan,
            x,
            close,
            x + half,
            close,
            double.nan,
            double.nan,
          ]);
      }
    }
    final strokeWidth = style == CandlestickStyle.candle ? 1.0 : 1.5;
    return [
      PathMark(
        key: risingKey,
        points: Float64List.fromList(rising),
        color: risingColor,
        strokeWidth: strokeWidth,
      ),
      PathMark(
        key: fallingKey,
        points: Float64List.fromList(falling),
        color: fallingColor,
        strokeWidth: strokeWidth,
      ),
      if (style == CandlestickStyle.candle)
        RectsMark(
          key: key,
          corners: corners,
          color: risingColor,
          colors: colors,
        ),
    ];
  }
}
