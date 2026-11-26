import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

void main() {
  const red = Color(0xFFFF0000);
  const blue = Color(0xFF0000FF);

  group('boxStatsOf', () {
    test('gives the quartiles, interpolated between the values', () {
      final stats = boxStatsOf([9, 1, 8, 2, 7, 3, 6, 4, 5]);
      expect((stats.q1, stats.median, stats.q3), (3, 5, 7));
      expect((stats.low, stats.high), (1, 9));
      expect(stats.outliers, isEmpty);

      expect(boxStatsOf([1, 2, 3, 4]).median, 2.5);
    });

    test('leaves the values too far away out of the whiskers', () {
      final stats = boxStatsOf([1, 2, 3, 4, 5, 6, 7, 8, 9, 100, -50]);
      expect(stats.outliers, [-50, 100]);
      expect((stats.low, stats.high), (1, 9));
    });
  });

  group('HistogramLayer', () {
    test('cuts the values into round bins and counts them', () {
      const layer = HistogramLayer(
        key: 'h',
        values: [0.1, 0.4, 1.2, 1.9, 2, 3.7],
        color: red,
        binCount: 4,
      );
      final bins = layer.bins;
      expect(bins.first.min, 0);
      expect(bins.last.max, 4);
      expect([for (final bin in bins) bin.count], [2, 2, 1, 1]);
    });

    test('puts a value at the end of the last bin in it', () {
      const layer = HistogramLayer(
        key: 'h',
        values: [0, 1, 2],
        color: red,
        edges: [0, 1, 2],
      );
      expect([for (final bin in layer.bins) bin.count], [1, 2]);
    });

    test('with density, bars of a total area of 1', () {
      const layer = HistogramLayer(
        key: 'h',
        values: [0, 0.5, 1, 1.5],
        color: red,
        edges: [0, 1, 2],
        density: true,
      );
      final corners = (layer.build().single as RectsMark).corners;
      var area = 0.0;
      for (var i = 0; i < corners.length; i += 4) {
        area += (corners[i + 2] - corners[i]) * corners[i + 3];
      }
      expect(area, moreOrLessEquals(1));
    });
  });

  group('StackedAreaLayer', () {
    test('starts each area where the one below ends', () {
      const layer = StackedAreaLayer(
        key: 's',
        x: [0, 1],
        series: [
          (label: 'a', color: red, y: [1, 2]),
          (label: 'b', color: blue, y: [3, 4]),
        ],
      );
      final [a, b] = [
        for (final mark in layer.build()) (mark as ShapesMark).shapes.single,
      ];
      // Along the top from left to right, then back along the bottom.
      expect(a, [0, 1, 1, 2, 1, 0, 0, 0]);
      expect(b, [0, 4, 1, 6, 1, 2, 0, 1]);
    });

    test('normalized, adds up to 100', () {
      const layer = StackedAreaLayer(
        key: 's',
        x: [0],
        series: [
          (label: 'a', color: red, y: [1]),
          (label: 'b', color: blue, y: [3]),
        ],
        normalized: true,
      );
      final top = (layer.build().last as ShapesMark).shapes.single;
      expect(top[1], 100);
    });

    test('a hit on an area has the label of its series', () {
      const layer = StackedAreaLayer(
        key: 's',
        x: [0],
        series: [
          (label: 'a', color: red, y: [1])
        ],
      );
      expect(layer.itemOfMark(layer.keyOf(layer.series.first), 0), 'a');
    });
  });

  group('ErrorBarLayer', () {
    test('a hit on a bar gives its item', () {
      final layer = ErrorBarLayer.from(
        const [(x: 0.0, y: 1.0, e: 0.5), (x: 1.0, y: 2.0, e: 0.5)],
        key: 'e',
        x: (item) => item.x,
        y: (item) => item.y,
        error: (item) => item.e,
        color: red,
      );
      // The tenth point of the path is the start of the second bar.
      expect(layer.itemOfMark('e', 9), (x: 1.0, y: 2.0, e: 0.5));
    });

    test('draws a bar and two caps a third of the gap wide', () {
      const layer = ErrorBarLayer(
        key: 'e',
        x: [0, 3],
        y: [10, 20],
        error: [1, 2],
        color: red,
      );
      final points = (layer.build().single as PathMark).points;
      final finite = [
        for (var i = 0; i < 18; i += 2)
          if (!points[i].isNaN) (points[i], points[i + 1]),
      ];
      expect(finite,
          [(0, 9), (0, 11), (-0.5, 9), (0.5, 9), (-0.5, 11), (0.5, 11)]);
    });
  });

  group('ColorBar', () {
    testWidgets('of a surface, blends from its lowest to its highest height', (
      tester,
    ) async {
      final bar = ColorBar.ofSurface(
        const SurfaceLayer(
          key: 's',
          values: [0, 3, 7, 10],
          columns: 2,
          x: (min: 0, max: 1),
          y: (min: 0, max: 1),
        ),
      );
      expect(bar.range, (min: 0, max: 10));
      expect(bar.levels.first, greaterThanOrEqualTo(0));
      expect(bar.levels.last, lessThanOrEqualTo(10));
      await tester.pumpWidget(
        Directionality(textDirection: TextDirection.ltr, child: bar),
      );
      expect(tester.takeException(), isNull);
    });
  });

  test('areaBetween goes along the top, then back along the bottom', () {
    expect(
      areaBetween(
        Float64List.fromList([0, 5, 1, 6]),
        Float64List.fromList([0, 0, 1, 1]),
      ),
      [0, 5, 1, 6, 1, 1, 0, 0],
    );
  });
}
