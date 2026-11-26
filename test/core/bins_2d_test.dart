import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

void main() {
  group('Histogram2DLayer', () {
    const layer = Histogram2DLayer(
      key: 'h',
      x: [0.5, 0.6, 1.5, 0.5],
      y: [0.5, 0.7, 0.5, 1.5],
      xEdges: [0, 1, 2],
      yEdges: [0, 1, 2],
    );

    test('counts the points in each bin, leaving the empty ones out', () {
      expect(layer.bins, [
        (x: (min: 0.0, max: 1.0), y: (min: 0.0, max: 1.0), count: 2),
        (x: (min: 0.0, max: 1.0), y: (min: 1.0, max: 2.0), count: 1),
        (x: (min: 1.0, max: 2.0), y: (min: 0.0, max: 1.0), count: 1),
      ]);
      expect(layer.countRange, (min: 0, max: 2));
    });

    test('colors the bins by their counts', () {
      final bins = layer.build().single as RectsMark;
      expect(bins.corners.sublist(0, 4), [0, 0, 1, 1]);
      expect(bins.colors!.first, ColorScale.viridis.at(1));
      expect(bins.colors![1], ColorScale.viridis.at(0.5));
    });

    test('a hit on a bin has the bin', () {
      expect((layer.itemOfMark('h', 0) as Histogram2DBin).count, 2);
    });

    test('cuts the points into round bins by default', () {
      final bins = const Histogram2DLayer(
        key: 'h',
        x: [0, 10],
        y: [0, 10],
        xBinCount: 2,
        yBinCount: 2,
      ).bins;
      expect(bins.first.x, (min: 0, max: 5));
      expect(bins.last.y, (min: 5, max: 10));
    });
  });

  group('HexbinLayer', () {
    test('puts nearby points in the same hexagon', () {
      const layer = HexbinLayer(
        key: 'h',
        x: [0, 0.01, 1, 0.5],
        y: [0, 0.01, 1, 0.5],
        gridSize: 4,
      );
      final counts = [for (final bin in layer.bins) bin.count]..sort();
      expect(counts, [1, 1, 2]);
      expect(layer.countRange, (min: 1, max: 2));
    });

    test('regular hexagons where the plot shows the range of the points', () {
      const layer = HexbinLayer(
        key: 'h',
        x: [0, 10],
        y: [0, 1],
        gridSize: 5,
      );
      final shape = (layer.build().single as ShapesMark).shapes.first;
      // In the plot, from 0 to 1 along each axis.
      final corners = [
        for (var i = 0; i < 12; i += 2) Offset(shape[i] / 10, shape[i + 1]),
      ];
      final middle = corners.reduce((a, b) => a + b) / 6;
      for (final corner in corners) {
        expect((corner - middle).distance, closeTo(0.2 / math.sqrt(3), 1e-9));
      }
    });

    test('leaves out the hexagons with fewer than minCount points', () {
      const layer = HexbinLayer(
        key: 'h',
        x: [0, 0, 1],
        y: [0, 0, 1],
        minCount: 2,
      );
      expect(layer.bins.single.count, 2);
      expect(layer.itemOfMark('h', 0), layer.bins.single);
    });
  });
}
