import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

void main() {
  const red = Color(0xFFFF0000);
  const blue = Color(0xFF0000FF);

  group('kernelDensityOf', () {
    test('has an area of 1', () {
      final (:x, :density) = kernelDensityOf([1, 2, 2, 3, 7], points: 400);
      var area = 0.0;
      for (var i = 1; i < x.length; i++) {
        area += (x[i] - x[i - 1]) * (density[i] + density[i - 1]) / 2;
      }
      // Cut 2 bandwidths beyond the values: a little of each bell is left
      // out.
      expect(area, closeTo(1, 0.03));
    });

    test('of a single value, is a bell curve of the given bandwidth', () {
      final (:x, :density) =
          kernelDensityOf([0], bandwidth: 1, points: 5, cut: 2);
      expect(x, [-2, -1, 0, 1, 2]);
      expect(density[2], closeTo(1 / math.sqrt(2 * math.pi), 1e-12));
      expect(density[0], closeTo(density[4], 1e-12));
    });

    test('leaves NaN out, and gives nothing without values', () {
      expect(kernelDensityOf([double.nan]).x, isEmpty);
      expect(kernelDensityOf([1, double.nan], bandwidth: 1).density,
          everyElement(isNot(isNaN)));
    });

    test("Scott's rule: the deviation times n to the -1/5", () {
      // A standard deviation of 1 for [-1, 0, 1].
      expect(scottBandwidth([-1, 0, 1]), closeTo(math.pow(3, -0.2), 1e-12));
      expect(scottBandwidth([4, 4]), 1);
    });
  });

  group('DensityLayer', () {
    test('a curve, over a filled area', () {
      const layer = DensityLayer(
        key: 'd',
        values: [1, 2, 3],
        color: red,
        points: 10,
      );
      final [area, curve] = layer.build();
      expect((curve as PathMark).points.length, 20);
      expect(curve.key, 'd');
      expect((area as ShapesMark).shapes.single.length, 40);
      expect(area.color.a, closeTo(0.25, 1e-3));
    });

    test('without filling, only the curve', () {
      const layer = DensityLayer(
        key: 'd',
        values: [1, 2, 3],
        color: red,
        filled: false,
      );
      expect(layer.build().single, isA<PathMark>());
    });
  });

  group('ViolinLayer', () {
    test('a violin per sample, as wide as width where it is widest', () {
      const layer = ViolinLayer(
        key: 'v',
        x: [0, 1],
        samples: [
          [1, 2, 2, 3],
          [5, 6, 9],
        ],
        color: red,
        width: 0.5,
      );
      final violins = layer.build().first as ShapesMark;
      expect(violins.shapes, hasLength(2));
      for (final (i, shape) in violins.shapes.indexed) {
        var (left, right) = (double.infinity, double.negativeInfinity);
        var (bottom, top) = (double.infinity, double.negativeInfinity);
        for (var j = 0; j < shape.length; j += 2) {
          left = math.min(left, shape[j]);
          right = math.max(right, shape[j]);
          bottom = math.min(bottom, shape[j + 1]);
          top = math.max(top, shape[j + 1]);
        }
        expect(left, closeTo(i - 0.25, 1e-9));
        expect(right, closeTo(i + 0.25, 1e-9));
        // Cut at the smallest and the largest values.
        expect((bottom, top), i == 0 ? (1, 3) : (5, 9));
      }
    });

    test('a hit on a violin has the stats of its sample', () {
      const layer = ViolinLayer(
        key: 'v',
        x: [0],
        samples: [
          [1, 2, 3, 4, 5],
        ],
        color: blue,
      );
      final stats = layer.itemOfMark('v', 0) as BoxStats;
      expect(stats.median, 3);
      // Its outline and its quartiles too.
      expect((layer.itemOfMark(layer.outlineKey, 100) as BoxStats).q3, 4);
      expect((layer.itemOfMark(layer.quartilesKey, 3) as BoxStats).q1, 2);
    });

    test('draws its median and quartiles, unless told not to', () {
      const samples = <List<double>>[
        [1, 2, 3, 4, 5],
      ];
      List<Object> keysOf(ViolinLayer layer) =>
          [for (final mark in layer.build()) mark.key];
      const layer = ViolinLayer(key: 'v', x: [0], samples: samples, color: red);
      expect(keysOf(layer), contains(layer.quartilesKey));
      expect(
        keysOf(
          const ViolinLayer(
            key: 'v',
            x: [0],
            samples: samples,
            color: red,
            quartiles: false,
          ),
        ),
        isNot(contains(layer.quartilesKey)),
      );
    });
  });
}
