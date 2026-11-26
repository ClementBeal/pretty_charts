import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

void main() {
  group('QuiverLayer', () {
    test('an arrow from each point along its vector, times the scale', () {
      const layer = QuiverLayer(
        key: 'q',
        x: [0, 1],
        y: [0, 1],
        u: [1, 0],
        v: [0, 2],
        scale: 0.5,
      );
      final arrows = (layer.build().single as ShapesMark).shapes;
      // The tip is the fourth point.
      expect(arrows[0].sublist(6, 8), [0.5, 0]);
      expect(arrows[1].sublist(6, 8), [1, 2]);
    });

    test('by default, the longest arrow fits between two arrows', () {
      const layer = QuiverLayer(
        key: 'q',
        x: [0, 1, 0, 1],
        y: [0, 0, 1, 1],
        u: [10, 5, 0, 0],
        v: [0, 0, 0, 0],
      );
      final arrows = (layer.build().single as ShapesMark).shapes;
      // 4 arrows in the plot from 0 to 1: half of it apart.
      expect(arrows[0][6], closeTo(0.45, 1e-9));
      expect(arrows[1][6], closeTo(1 + 0.225, 1e-9));
      // Nothing to draw for a vector of 0.
      expect(arrows[2].toSet(), {0, 1});
    });

    test('computes a field on a grid', () {
      final layer = QuiverLayer.function(
        (x, y) => (-y, x),
        key: 'q',
        x: (min: -1, max: 1),
        y: (min: -1, max: 1),
        resolution: 3,
      );
      expect(layer.arrows, hasLength(9));
      expect(layer.arrows[1], (x: 0.0, y: -1.0, u: 1.0, v: 0.0));
      expect(layer.itemAt(1), layer.arrows[1]);
      expect(layer.magnitudeRange!.min, 0);
    });

    test('with a color scale, colors each arrow by its length', () {
      const layer = QuiverLayer(
        key: 'q',
        x: [0, 1],
        y: [0, 0],
        u: [1, 3],
        v: [0, 0],
        colorScale: ColorScale.viridis,
      );
      final arrows = layer.build().single as ShapesMark;
      expect(
          arrows.colors, [ColorScale.viridis.at(0), ColorScale.viridis.at(1)]);
    });
  });

  group('StreamlineLayer', () {
    test('lines along the field, which never come close to each other', () {
      final layer = StreamlineLayer.function(
        (x, y) => (1, 0),
        key: 's',
        x: (min: 0, max: 1),
        y: (min: 0, max: 1),
        density: 0.5,
      );
      final lines = layer.lines;
      // A line per row of cells, across the plot.
      expect(lines, hasLength(15));
      for (final line in lines) {
        expect(line.map((point) => point.dy).toSet(), hasLength(1));
        expect(line.first.dx, lessThan(0.05));
        expect(line.last.dx, greaterThan(0.95));
      }
    });

    test('follows a circle around its middle', () {
      final layer = StreamlineLayer.function(
        (x, y) => (-y, x),
        key: 's',
        x: (min: -1, max: 1),
        y: (min: -1, max: 1),
      );
      for (final line in layer.lines) {
        final radius = line.first.distance;
        for (final point in line) {
          expect(point.distance, closeTo(radius, 0.02));
        }
      }
    });

    test('blends a grid of vectors', () {
      const layer = StreamlineLayer(
        key: 's',
        u: [1, 1, 1, 1],
        v: [0, 0, 0, 0],
        columns: 2,
        x: (min: 0, max: 1),
        y: (min: 0, max: 1),
        density: 0.2,
      );
      expect(layer.lines, isNotEmpty);
      final [lines, arrows] = layer.build();
      // The lines one after the other, a gap after each.
      expect((lines as PathMark).points.where((value) => value.isNaN).length,
          layer.lines.length * 2);
      expect((arrows as ShapesMark).shapes, hasLength(layer.lines.length));
    });

    test('an arrow pointing the way the field flows', () {
      final layer = StreamlineLayer.function(
        (x, y) => (-1, 0),
        key: 's',
        x: (min: 0, max: 1),
        y: (min: 0, max: 1),
        density: 0.2,
      );
      final arrow = (layer.build().last as ShapesMark).shapes.first;
      // The tip, in the middle, left of the two other corners.
      expect(arrow[2], lessThan(arrow[0]));
      expect(arrow[2], lessThan(arrow[4]));
    });
  });
}
