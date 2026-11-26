import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

class _Place {
  const _Place(this.name, {this.value = 0, this.children = const []});

  final String name;
  final double value;
  final List<_Place> children;
}

void main() {
  const red = Color(0xFFFF0000);
  const blue = Color(0xFF0000FF);

  group('SunburstLayer', () {
    const places = [
      _Place('Europe', children: [
        _Place('France', value: 3),
        _Place('Spain', value: 1),
      ]),
      _Place('Asia', value: 4),
    ];

    SunburstLayer<_Place> layer({double hole = 0}) => SunburstLayer.from(
          places,
          key: 's',
          value: (place) => place.value,
          name: (place) => place.name,
          color: (place) => place.name == 'Europe' ? red : blue,
          children: (place) => place.children,
          hole: hole,
        );

    test('an inner ring of the top items, their children around them', () {
      final segments = layer().build().first as RectsMark;
      expect(segments.corners, [
        // Europe, then its countries within its angle, in the outer ring.
        0, 0, 0.5, 0.5, //
        0, 0.5, 0.375, 1,
        0.375, 0.5, 0.5, 1,
        // Asia, which has no children.
        0.5, 0, 1, 0.5,
      ]);
      expect(segments.itemKeys,
          ['Europe', ('Europe', 'France'), ('Europe', 'Spain'), 'Asia']);
    });

    test('children are lighter than their parent', () {
      final segments = layer().build().first as RectsMark;
      expect(segments.colors![0], red);
      expect(segments.colors![1].g, closeTo(0.2, 1e-9));
    });

    test('leaves a hole in the middle', () {
      final corners = (layer(hole: 0.2).build().first as RectsMark).corners;
      expect(corners.sublist(0, 4), closeToAll([0, 0.2, 0.5, 0.6]));
    });

    test('a hit on a segment of any level has its item', () {
      expect(layer().itemAt(2)!.name, 'Spain');
      expect(layer().legendEntries.map((entry) => entry.label),
          ['Europe', 'Asia']);
    });
  });

  group('SankeyLayer', () {
    SankeyLayer<Object> layer({String? focused}) => SankeyLayer(
          key: 'k',
          from: const ['Coal', 'Gas', 'Power', 'Power'],
          to: const ['Power', 'Power', 'Homes', 'Industry'],
          values: const [3, 1, 2, 2],
          color: (node) => node == 'Coal' ? red : blue,
          nodeWidth: 0.1,
          nodeGap: 0,
          focused: focused,
        );

    test('nodes in columns, as high as what goes through them', () {
      final nodes = layer().build()[1] as RectsMark;
      expect(nodes.itemKeys, ['Coal', 'Power', 'Gas', 'Homes', 'Industry']);
      List<double> rectOf(int i) => nodes.corners.sublist(i * 4, i * 4 + 4);
      // The fullest columns, of 4, fill the height.
      expect(rectOf(0), closeToAll([0, 0.25, 0.1, 1]));
      expect(rectOf(2), closeToAll([0, 0, 0.1, 0.25]));
      expect(rectOf(1), closeToAll([0.45, 0, 0.55, 1]));
      expect(rectOf(3), closeToAll([0.9, 0.5, 1, 1]));
    });

    test('a link as wide as its value, from a node to the next one', () {
      final links = layer().build().first as ShapesMark;
      final coal = links.shapes.first;
      // Along its top, from the right of Coal to the left of Power.
      expect(coal.sublist(0, 2), closeToAll([0.1, 1]));
      final half = coal.length ~/ 2;
      expect(coal.sublist(half - 2, half), closeToAll([0.45, 1]));
      // Back along its bottom, 3 / 4 lower.
      expect(coal.sublist(half, half + 2), closeToAll([0.45, 0.25]));
      expect(coal.sublist(coal.length - 2), closeToAll([0.1, 0.25]));
    });

    test('names beside the nodes, on the left in the last column', () {
      final marks = layer().build();
      final [right, left] = marks.whereType<TextMark>().toList();
      expect(right.texts, ['Coal', 'Power', 'Gas']);
      expect(right.anchor, TextAnchor.start);
      expect(left.texts, ['Homes', 'Industry']);
      expect(left.anchor, TextAnchor.end);
      // At the left side of the node.
      expect(left.positions.first, 0.9);
    });

    test('fades the links away from the focused node', () {
      final colors =
          (layer(focused: 'Gas').build().first as ShapesMark).colors!;
      expect(colors[0].a, lessThan(colors[1].a));
    });

    test('a hit on a node has its name, on a link its item', () {
      final flows = [(from: 'a', to: 'b', value: 1.0)];
      final layer = SankeyLayer.from(
        flows,
        key: 'k',
        from: (flow) => flow.from,
        to: (flow) => flow.to,
        value: (flow) => flow.value,
        color: (_) => red,
      );
      expect(layer.itemOfMark('k', 1), 'b');
      expect(layer.itemOfMark(layer.linksKey, 0), flows.first);
    });

    test('ends a loop', () {
      const layer = SankeyLayer(
        key: 'k',
        from: ['a', 'b'],
        to: ['b', 'a'],
        values: [1, 1],
        color: _red,
      );
      expect((layer.build()[1] as RectsMark).corners, hasLength(8));
    });
  });
}

Color _red(String node) => const Color(0xFFFF0000);

/// Matches a list of numbers each within 1e-9 of those of [expected].
Matcher closeToAll(List<num> expected) => pairwiseCompare<num, num>(
      expected,
      (expected, actual) => (expected - actual).abs() < 1e-9,
      'close to',
    );
