import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

void main() {
  const red = Color(0xFFFF0000);
  const green = Color(0xFF00FF00);

  group('GaugeLayer', () {
    test('an arc around the sweep, centered on the top, filled to the value',
        () {
      const layer = GaugeLayer(key: 'g', value: 25, color: red, sweep: 0.5);
      final marks = layer.build();
      final track = marks.first as RectsMark;
      expect(track.corners, [-0.25, 0.8, 0.25, 1]);
      final value = marks.whereType<RectsMark>().firstWhere(
            (mark) => mark.key == 'g',
          );
      expect(value.corners, [-0.25, 0.8, -0.125, 1]);
      expect(layer.itemOfMark('g', 0), 25);
    });

    test('a value out of the range stops at its end', () {
      const layer = GaugeLayer(key: 'g', value: 150, color: red);
      expect(layer.angleOf(150), 0.375);
      expect(layer.angleOf(-3), -0.375);
    });

    test('with a needle, a line along the radius of the value', () {
      const layer = GaugeLayer(
        key: 'g',
        value: 50,
        color: red,
        needle: true,
        bands: [(from: 80, to: 100, color: green)],
      );
      final marks = layer.build();
      final needle = marks.whereType<PathMark>().single;
      expect(needle.points, [0, 0, 0, 0.9]);
      final bands = marks.whereType<RectsMark>().firstWhere(
            (mark) => mark.key == layer.bandsKey,
          );
      expect(bands.corners, closeToAll([0.225, 0.8, 0.375, 1]));
    });

    test('writes the value, and the ends of the range', () {
      const layer = GaugeLayer(key: 'g', value: 12.50, color: red, max: 40);
      final texts = layer.build().whereType<TextMark>().toList();
      expect(texts.first.texts, ['12.5']);
      expect(texts.last.texts, ['0', '40']);
    });
  });

  group('FunnelLayer', () {
    const layer = FunnelLayer(
      key: 'f',
      values: [100, 40, 10],
      names: ['Visits', 'Carts', 'Purchases'],
      colors: [red],
    );

    test('bars centered on 0, the first stage at the top', () {
      final bars = layer.build()[1] as RectsMark;
      expect(bars.corners.sublist(0, 4), [-50, 1.65, 50, 2.35]);
      expect(bars.corners.sublist(8, 12), [-5, -0.35, 5, 0.35]);
      expect(layer.categories, ['Purchases', 'Carts', 'Visits']);
    });

    test('a band from each bar to the next one', () {
      final bands = (layer.build().first as ShapesMark).shapes;
      expect(bands, hasLength(2));
      expect(bands.first, [-50, 1.65, 50, 1.65, 20, 1.35, -20, 1.35]);
    });

    test('writes the value and its share of the first stage', () {
      final texts = layer.build().last as TextMark;
      expect(texts.texts, ['100 · 100 %', '40 · 40 %', '10 · 10 %']);
    });
  });

  group('CalendarHeatmapLayer', () {
    // A Monday, then the next Wednesday twice, and the Sunday after.
    final layer = CalendarHeatmapLayer(
      key: 'c',
      dates: [
        DateTime(2026, 11, 2),
        DateTime(2026, 11, 4, 9),
        DateTime(2026, 11, 4, 18),
        DateTime(2026, 11, 8),
      ],
      values: const [1, 2, 3, 4],
    );

    test('every day between the first and the last, their values added up', () {
      final days = layer.days;
      expect(days, hasLength(7));
      expect(days[2], (date: DateTime(2026, 11, 4), value: 5.0));
      expect(days[1].value, isNull);
      expect(layer.valueRange, (min: 1, max: 5));
    });

    test('a column per week, from Monday at the top', () {
      final cells = layer.build().single as RectsMark;
      final monday = TimeScale.valueOf(DateTime(2026, 11, 2));
      final nextMonday = TimeScale.valueOf(DateTime(2026, 11, 9));
      // Monday, at the top, place of 'Mon'.
      expect(cells.corners.sublist(0, 4), [monday, 5.5, nextMonday, 6.5]);
      // Sunday, at the bottom, in the same week.
      expect(cells.corners.sublist(24, 28), [monday, -0.5, nextMonday, 0.5]);
      expect(CalendarHeatmapLayer.weekdays.indexOf('Mon'), 6);
    });

    test('days without a value in the empty color', () {
      final cells = layer.build().single as RectsMark;
      expect(cells.colors![1], layer.emptyColor);
      expect(cells.colors![2], ColorScale.greens.at(1));
      expect(layer.itemAt(1), (date: DateTime(2026, 11, 3), value: null));
    });
  });
}

/// Matches a list of numbers each within 1e-9 of those of [expected].
Matcher closeToAll(List<num> expected) => pairwiseCompare<num, num>(
      expected,
      (expected, actual) => (expected - actual).abs() < 1e-9,
      'close to',
    );
