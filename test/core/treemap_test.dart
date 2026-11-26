import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts_next.dart';
import 'package:pretty_charts/src/core/mark_painting.dart';
import 'package:pretty_charts/src/core/marks_transition.dart';

class _Place {
  const _Place(this.name, {this.value = 0, this.children = const []});

  final String name;
  final double value;
  final List<_Place> children;
}

void main() {
  const red = Color(0xFFFF0000);
  const green = Color(0xFF00FF00);
  const blue = Color(0xFF0000FF);

  TreemapLayer<Object> layer(
    List<double> values, {
    double aspectRatio = 1,
  }) =>
      TreemapLayer(
        key: 'treemap',
        values: values,
        names: [for (var i = 0; i < values.length; i++) 'n$i'],
        colors: [for (var i = 0; i < values.length; i++) red],
        aspectRatio: aspectRatio,
      );

  /// The tiles of [mark] as rectangles, for readable expectations.
  List<Rect> tilesOf(RectsMark mark) => [
        for (var i = 0; i < mark.corners.length; i += 4)
          Rect.fromLTRB(
            mark.corners[i],
            mark.corners[i + 1],
            mark.corners[i + 2],
            mark.corners[i + 3],
          ),
      ];

  double areaOf(Rect rect) => rect.width * rect.height;

  test('gives each value an area in proportion, filling the square', () {
    final [tiles as RectsMark, _] = layer([5, 1, 3, 1]).build();
    final rects = tilesOf(tiles);

    // From the largest.
    expect(tiles.itemKeys, ['n0', 'n2', 'n1', 'n3']);
    expect(
      rects.map(areaOf),
      [
        for (final value in [5, 3, 1, 1]) closeTo(value / 10, 1e-9)
      ],
    );
    expect(
      rects.fold(Rect.zero, (all, rect) => all.expandToInclude(rect)),
      const Rect.fromLTRB(0, 0, 1, 1),
    );
  });

  test('lays the tiles out as squarely as the paper of Bruls et al.', () {
    // Their example: a rectangle of 6 by 4, values adding up to its area.
    final [tiles as RectsMark, _] =
        layer([6, 6, 4, 3, 2, 2, 1], aspectRatio: 1.5).build();
    // Back in the units of the paper, y going down from the top.
    final rects = [
      for (final rect in tilesOf(tiles))
        Rect.fromLTRB(
          rect.left * 6,
          (1 - rect.bottom) * 4,
          rect.right * 6,
          (1 - rect.top) * 4,
        ),
    ];

    // The two 6s in a column on the left, the 4 and the 3 in a row at the
    // top of what is left, then the 2s and the 1 side by side below.
    expect(rects[0], _rectCloseTo(const Rect.fromLTRB(0, 0, 3, 2)));
    expect(rects[1], _rectCloseTo(const Rect.fromLTRB(0, 2, 3, 4)));
    expect(
        rects[2], _rectCloseTo(const Rect.fromLTRB(3, 0, 3 + 12 / 7, 7 / 3)));
    expect(
        rects[3], _rectCloseTo(const Rect.fromLTRB(3 + 12 / 7, 0, 6, 7 / 3)));
    expect(rects[4], _rectCloseTo(const Rect.fromLTRB(3, 7 / 3, 4.2, 4)));
    expect(rects[5], _rectCloseTo(const Rect.fromLTRB(4.2, 7 / 3, 5.4, 4)));
    expect(rects[6], _rectCloseTo(const Rect.fromLTRB(5.4, 7 / 3, 6, 4)));
  });

  test('lays the tiles out for the shape of the plot', () {
    final [tiles as RectsMark, _] = layer([1, 1], aspectRatio: 2).build();

    // In a plot twice as wide as high, side by side, each one square.
    expect(tilesOf(tiles), [
      const Rect.fromLTRB(0, 0, 0.5, 1),
      const Rect.fromLTRB(0.5, 0, 1, 1),
    ]);
  });

  test('a value of 0, negative or missing has no tile', () {
    final [tiles as RectsMark, labels as TextMark] =
        layer([1, 0, -2, double.nan, 1]).build();

    expect(tiles.itemKeys, ['n0', 'n4']);
    expect(labels.texts, ['n0', 'n4']);
  });

  test('writes the label of each tile in its middle, within it', () {
    final [tiles as RectsMark, labels as TextMark] = TreemapLayer<Object>(
      key: 'treemap',
      values: const [3, 1],
      names: const ['a', 'b'],
      colors: const [red, green],
      aspectRatio: 2,
      label: (name, value, share) => '$name ${(share * 100).round()} %',
    ).build();

    expect(labels.texts, ['a 75 %', 'b 25 %']);
    expect(labels.positions, [0.375, 0.5, 0.875, 0.5]);
    expect(labels.bounds, tiles.corners);
    expect(labels.itemKeys, tiles.itemKeys);
  });

  group('with children', () {
    const places = <_Place>[
      _Place(
        'Europe',
        children: [
          _Place('France', value: 3),
          _Place('Spain', value: 1),
        ],
      ),
      _Place('Oceania', value: 4),
    ];
    final continentColors = {'Europe': blue, 'Oceania': green};
    TreemapLayer<_Place> treemap(List<_Place> places) => TreemapLayer.from(
          places,
          key: 'population',
          value: (place) => place.value,
          name: (place) => place.name,
          color: (continent) => continentColors[continent.name]!,
          children: (place) => place.children,
          // Room for two squares side by side.
          aspectRatio: 2,
        );

    test('lays the children out within their group, in its color', () {
      final [tiles as RectsMark, _] = treemap(places).build();
      final rects = tilesOf(tiles);

      // Europe, worth the 4 of its countries, comes first: in the left half,
      // France and Spain side by side in it.
      expect(tiles.itemKeys, [
        ('Europe', 'France'),
        ('Europe', 'Spain'),
        'Oceania',
      ]);
      expect(rects[0], _rectCloseTo(const Rect.fromLTRB(0, 0, 0.375, 1)));
      expect(rects[1], _rectCloseTo(const Rect.fromLTRB(0.375, 0, 0.5, 1)));
      expect(rects[2], const Rect.fromLTRB(0.5, 0, 1, 1));
      expect(tiles.colors, [blue, blue, green]);
    });

    test('has a line in the legend per group', () {
      expect(
        treemap(places)
            .legendEntries
            .map((entry) => (entry.label, entry.color)),
        [('Europe', blue), ('Oceania', green)],
      );
    });

    test('a tile is hit, with the item it comes from', () {
      final layer = treemap(places);
      const plotArea = Rect.fromLTWH(0, 0, 200, 200);
      final hit = hitTestMarks(
        layer.build(),
        // The right half: Oceania.
        const Offset(150, 100),
        const Cartesian(x: LinearScale(0, 1), y: LinearScale(0, 1)),
        plotArea,
        maxDistance: 24,
      );

      expect(hit?.index, 2);
      expect(hit?.color, green);
      expect(layer.itemAt(hit!.index)?.name, 'Oceania');
    });

    test('each tile moves to the tile of the same name in its group', () {
      final [before as RectsMark, _] = treemap(places).build();
      final [after as RectsMark, _] = treemap([
        places.first,
        const _Place('Oceania', value: 12),
      ]).build();
      final [(from as RectsMark, to as RectsMark)] =
          _steps(MarksTransition([before], [after]));

      // Oceania grows to three quarters, taking the left: the tiles change
      // places, each to its own.
      expect(after.itemKeys!.first, 'Oceania');
      expect(
        from.corners.sublist(0, 4),
        _closeToAll(before.corners.sublist(8, 12)),
      );
      expect(
        to.corners.sublist(0, 4),
        _closeToAll(after.corners.sublist(0, 4)),
      );
    });
  });

  test('the border of the tiles carries through a transition', () {
    final start = RectsMark(
      key: 'tiles',
      corners: Float64List.fromList([0, 0, 1, 1]),
      color: red,
    );
    final end = RectsMark(
      key: 'tiles',
      corners: Float64List.fromList([0, 0, 1, 1]),
      color: red,
      borderColor: const Color(0xFFFFFFFF),
      borderWidth: 2,
    );

    final halfway = lerpMark(start, end, 0.5) as RectsMark;

    expect(halfway.borderWidth, 1);
    expect(halfway.borderColor.a, closeTo(0.5, 0.01));
  });
}

/// The marks of [transition] at its start and at its end, in pairs.
List<(Mark, Mark)> _steps(MarksTransition transition) {
  final starts = transition.at(0);
  final ends = transition.at(0.999999);
  return [for (var i = 0; i < starts.length; i++) (starts[i], ends[i])];
}

Matcher _closeToAll(List<double> expected) =>
    orderedEquals([for (final value in expected) closeTo(value, 1e-5)]);

Matcher _rectCloseTo(Rect expected) => isA<Rect>()
    .having((rect) => rect.left, 'left', closeTo(expected.left, 1e-9))
    .having((rect) => rect.top, 'top', closeTo(expected.top, 1e-9))
    .having((rect) => rect.right, 'right', closeTo(expected.right, 1e-9))
    .having((rect) => rect.bottom, 'bottom', closeTo(expected.bottom, 1e-9));
