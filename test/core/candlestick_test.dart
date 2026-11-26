import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

void main() {
  const up = Color(0xFF00FF00);
  const down = Color(0xFFFF0000);

  CandlestickLayer<Object> candles({
    CandlestickStyle style = CandlestickStyle.candle,
  }) =>
      CandlestickLayer(
        key: 'c',
        x: const [0, 1, 2],
        open: const [10, 12, 11],
        high: const [13, 14, 12],
        low: const [9, 10, 8],
        close: const [12, 11, 11],
        style: style,
        risingColor: up,
        fallingColor: down,
      );

  test('a body from the open to the close, colored by the way it went', () {
    final bodies = candles().build().whereType<RectsMark>().single;
    // 70 % of the gap between two days.
    expect(bodies.corners.sublist(0, 4), [-0.35, 10, 0.35, 12]);
    expect(bodies.corners.sublist(4, 8), [0.65, 12, 1.35, 11]);
    expect(bodies.colors, [up, down, up]);
  });

  test('a wick from the low to the high, in the color of its candle', () {
    final [rising, falling, _] = candles().build();
    expect((rising as PathMark).points.sublist(0, 4), [0, 9, 0, 13]);
    expect(rising.color, up);
    expect((falling as PathMark).points.sublist(0, 4), [1, 10, 1, 14]);
  });

  test('as OHLC bars, a tick on each side, without bodies', () {
    final marks = candles(style: CandlestickStyle.ohlc).build();
    expect(marks.whereType<RectsMark>(), isEmpty);
    final falling = marks[1] as PathMark;
    // Its line, the tick of the open on the left, that of the close on the
    // right.
    expect(falling.points.sublist(6, 10), [0.65, 12, 1, 12]);
    expect(falling.points.sublist(12, 16), [1, 11, 1.35, 11]);
  });

  test('a hit on a candle or on its wick has its prices', () {
    final layer = candles();
    expect(
      layer.itemOfMark('c', 1),
      (open: 12.0, high: 14.0, low: 10.0, close: 11.0),
    );
    // The second rising candle, the third of all.
    expect((layer.itemOfMark(layer.risingKey, 4) as Ohlc).low, 8);
  });

  test('a hit gives the item it comes from', () {
    final days = [
      (date: DateTime(2026, 1, 1), o: 1.0, h: 2.0, l: 0.5, c: 1.5),
      (date: DateTime(2026, 1, 2), o: 1.5, h: 1.6, l: 1.0, c: 1.2),
    ];
    final layer = CandlestickLayer.from(
      days,
      key: 'c',
      x: (day) => day.date,
      open: (day) => day.o,
      high: (day) => day.h,
      low: (day) => day.l,
      close: (day) => day.c,
    );
    expect(layer.itemOfMark('c', 1), days[1]);
    // One day wide, at 70 %.
    final corners = layer.build().whereType<RectsMark>().single.corners;
    expect(corners[2] - corners[0], closeTo(0.7 * 24 * 3600 * 1000, 1));
  });
}
