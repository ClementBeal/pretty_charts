import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';
import 'package:pretty_charts/src/core/contours.dart';
import 'package:pretty_charts/src/core/mark_painting.dart';
import 'package:pretty_charts/src/core/marks_transition.dart';

void main() {
  const square = (min: 0.0, max: 2.0);

  /// A 3×3 grid over 0..2 along x and y.
  ContourLayer layer(
    List<double> values, {
    List<double>? levels,
    bool filled = true,
  }) =>
      ContourLayer(
        key: 'contours',
        values: values,
        columns: 3,
        x: square,
        y: square,
        levels: levels,
        filled: filled,
      );

  ContourMark markOf(ContourLayer layer) =>
      layer.build().whereType<ContourMark>().single;

  /// The area of a polygon given as x0, y0, x1, y1, …
  double areaOf(Float64List shape) {
    var area = 0.0;
    final count = shape.length ~/ 2;
    for (var i = 0; i < count; i++) {
      final j = (i + 1) % count;
      area += shape[i * 2] * shape[j * 2 + 1] - shape[j * 2] * shape[i * 2 + 1];
    }
    return area.abs() / 2;
  }

  double bandArea(Contours contours, int band) =>
      contours.bands[band].fold(0.0, (sum, shape) => sum + areaOf(shape));

  /// Values growing along x: 0, 1, 2 in each row.
  const slope = [0.0, 1.0, 2.0, 0.0, 1.0, 2.0, 0.0, 1.0, 2.0];

  group('ColorScale', () {
    const scale = ColorScale([Color(0xFF000000), Color(0xFFFFFFFF)]);

    test('goes from its first color to its last', () {
      expect(scale.at(0), const Color(0xFF000000));
      expect(scale.at(1), const Color(0xFFFFFFFF));
      expect(scale.at(0.5).r, closeTo(0.5, 0.01));
    });

    test('keeps the color of its end out of its range', () {
      expect(scale.at(-1), const Color(0xFF000000));
      expect(scale.at(2), const Color(0xFFFFFFFF));
    });
  });

  test('draws its levels at round values between the smallest and largest', () {
    final contours = ContourLayer.function(
      (x, y) => x + y,
      key: 'sum',
      x: (min: 0, max: 1),
      y: (min: 0, max: 1),
      resolution: 11,
      levelCount: 4,
    );

    // 0 to 2: neither 0 nor 2, where a region would be empty.
    expect(contours.contourLevels, [0.5, 1, 1.5]);
    expect(contours.valueRange, (min: 0, max: 2));
  });

  test('fills each region with as much area as its values cover', () {
    final contours = contoursOf(markOf(layer(slope, levels: [0.5, 1.5])));

    // x below 0.5, between 0.5 and 1.5, above 1.5, over a height of 2.
    expect(bandArea(contours, 0), closeTo(1, 1e-9));
    expect(bandArea(contours, 1), closeTo(2, 1e-9));
    expect(bandArea(contours, 2), closeTo(1, 1e-9));
  });

  test('draws one line per level, along it, from edge to edge', () {
    final contours = contoursOf(markOf(layer(slope, levels: [0.5])));
    final line = contours.lines.single;

    // Through both rows of cells, in one piece.
    expect(line.any((value) => value.isNaN), isFalse);
    expect(
      [for (var i = 0; i < line.length; i += 2) line[i]],
      everyElement(closeTo(0.5, 1e-9)),
    );
    // Up through the edges of the cells and their middles.
    expect(
      {for (var i = 1; i < line.length; i += 2) line[i]},
      {0, 0.5, 1, 1.5, 2},
    );
  });

  test('closes a line around a hill', () {
    final contours = contoursOf(
      markOf(layer([0, 0, 0, 0, 1, 0, 0, 0, 0], levels: [0.5])),
    );
    final line = contours.lines.single;

    // Across the 4 edges from the top of the hill, and the 4 lines from it
    // to the middles of the cells, then back to its start.
    expect(line.length ~/ 2, 9);
    expect(line.any((value) => value.isNaN), isFalse);
    expect(line.sublist(line.length - 2), line.sublist(0, 2));
  });

  test(
      'where the corners of a cell cross, the lines are the edges of the '
      'regions', () {
    // Each corner of the single cell of a 2×2 grid, the high ones opposite.
    final mark = ContourMark(
      key: 'saddle',
      values: Float64List.fromList([1, 0, 0, 1]),
      columns: 2,
      x: (min: 0, max: 1),
      y: (min: 0, max: 1),
      levels: const [0.5],
      bandColors: const [Color(0xFF000000), Color(0xFFFFFFFF)],
    );
    final contours = contoursOf(mark);

    // The two regions share the cell, without gap nor overlap.
    expect(bandArea(contours, 0) + bandArea(contours, 1), closeTo(1, 1e-9));
    // Two lines, cutting off the two low corners: the middle, the mean of
    // the corners, is on the level, so each takes a quarter of the cell.
    expect(contours.lines.single.where((value) => value.isNaN), hasLength(2));
    expect(bandArea(contours, 0), closeTo(0.5, 1e-9));
  });

  test('leaves the cells with several missing corners empty', () {
    final contours = contoursOf(
      markOf(
        layer(
          [0, double.nan, 2, 0, double.nan, 2, 0, double.nan, 2],
          levels: [0.5],
        ),
      ),
    );

    expect(bandArea(contours, 0) + bandArea(contours, 1), 0);
    expect(contours.lines.single, isEmpty);
  });

  test('draws the values of a triangle up to its side', () {
    // Growing along x, below the diagonal from (0, 2) to (2, 0).
    const nan = double.nan;
    final contours = contoursOf(
      markOf(layer([0, 1, 2, 0, 1, nan, 0, nan, nan], levels: [0.5])),
    );
    final line = contours.lines.single;

    expect(bandArea(contours, 0) + bandArea(contours, 1), closeTo(2, 1e-9));
    // Left of x = 0.5, under the diagonal.
    expect(bandArea(contours, 0), closeTo(0.875, 1e-9));
    // One line, from the bottom to the diagonal.
    expect(line.any((value) => value.isNaN), isFalse);
    expect(
      [for (var i = 0; i < line.length; i += 2) line[i]],
      everyElement(closeTo(0.5, 1e-9)),
    );
    final heights = [for (var i = 1; i < line.length; i += 2) line[i]]..sort();
    expect(heights.first, closeTo(0, 1e-9));
    expect(heights.last, closeTo(1.5, 1e-9));
  });

  test('draws no regions when not filled, only lines', () {
    final mark = markOf(layer(slope, levels: [0.5], filled: false));

    expect(mark.bandColors, isNull);
    expect(mark.lineColors, hasLength(1));
  });

  test('a region is hit, with its range', () {
    final contours = layer(slope, levels: [0.5, 1.5]);
    const plotArea = Rect.fromLTWH(0, 0, 200, 200);
    final hit = hitTestMarks(
      contours.build(),
      // x = 1, in the middle region.
      const Offset(100, 100),
      const Cartesian(x: LinearScale(0, 2), y: LinearScale(0, 2)),
      plotArea,
      maxDistance: 24,
    )!;

    expect(hit.index, 1);
    expect(contours.itemOfMark(hit.mark.key, hit.index), (min: 0.5, max: 1.5));
    expect(
      contours.itemOfMark(hit.mark.key, 0),
      (min: double.negativeInfinity, max: 0.5),
    );
  });

  group('a transition', () {
    test('moves the values when the levels are as many', () {
      final from = markOf(layer(slope, levels: [0.5]));
      final to = markOf(layer([2, 1, 0, 2, 1, 0, 2, 1, 0], levels: [0.5]));

      final halfway =
          MarksTransition([from], [to]).at(0.5).single as ContourMark;

      expect(halfway.values, everyElement(1));
    });

    test(
        'fades the new contours in under the old ones, then the old ones '
        'out', () {
      final from = markOf(layer(slope, levels: [0.5]));
      final to = markOf(layer(slope, levels: [0.5, 1.5]));
      final transition = MarksTransition([from], [to]);

      // The new levels under the old ones.
      final [newer as ContourMark, older as ContourMark] = transition.at(0.25);
      expect(newer.levels, [0.5, 1.5]);
      expect(newer.opacity, closeTo(0.5, 1e-9));
      expect(older.opacity.clamp(0, 1), 1);

      final [_, fading as ContourMark] = transition.at(0.75);
      expect(fading.opacity, closeTo(0.5, 1e-9));
    });
  });

  testWidgets('a color bar shows the colors of the regions', (tester) async {
    final contours = layer(slope, levels: [0.5, 1.5]);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: ColorBar.of(contours)),
      ),
    );

    final bar = tester.widget<ColorBar>(find.byType(ColorBar));
    expect(bar.colors, hasLength(3));
    expect(bar.range, (min: 0, max: 2));
  });
}
