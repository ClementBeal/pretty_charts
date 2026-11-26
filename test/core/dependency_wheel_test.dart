import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts_next.dart';
import 'package:pretty_charts/src/core/mark_painting.dart';

typedef _Flow = ({String from, String to, double value});

void main() {
  const red = Color(0xFFFF0000);
  const green = Color(0xFF00FF00);
  const blue = Color(0xFF0000FF);
  const colors = {'a': red, 'b': green, 'c': blue};
  const wheel = Polar(angle: LinearScale(0, 1), radius: LinearScale(0, 1));

  DependencyWheelLayer<_Flow> layer(
    List<_Flow> flows, {
    double gap = 0,
    String? focused,
  }) =>
      DependencyWheelLayer.from(
        flows,
        key: 'wheel',
        from: (flow) => flow.from,
        to: (flow) => flow.to,
        value: (flow) => flow.value,
        color: (node) => colors[node]!,
        gap: gap,
        ringWidth: 0.1,
        focused: focused,
      );

  const flows = <_Flow>[
    (from: 'a', to: 'b', value: 2),
    (from: 'c', to: 'a', value: 1),
    (from: 'b', to: 'c', value: 1),
  ];

  test('gives each node an arc as long as the sum of its links', () {
    final [_, arcs as RectsMark, _] = layer(flows).build();

    // a: 2 + 1, b: 2 + 1, c: 1 + 1, out of 8.
    expect(arcs.itemKeys, ['a', 'b', 'c']);
    expect(arcs.corners, [
      0, 0.9, 0.375, 1, //
      0.375, 0.9, 0.75, 1, //
      0.75, 0.9, 1, 1,
    ]);
    expect(arcs.colors, [red, green, blue]);
  });

  test('leaves a gap between the arcs, around the circle', () {
    final [_, arcs as RectsMark, _] =
        layer([(from: 'a', to: 'b', value: 1)], gap: 0.1).build();

    expect(arcs.corners, [
      for (final value in [0.05, 0.9, 0.45, 1, 0.55, 0.9, 0.95, 1])
        closeTo(value, 1e-9),
    ]);
  });

  test('a link of 0, negative or missing is left out', () {
    final [links as ShapesMark, arcs as RectsMark, _] = layer([
      (from: 'a', to: 'b', value: 1),
      (from: 'a', to: 'c', value: 0),
      (from: 'b', to: 'c', value: double.nan),
    ]).build();

    expect(links.shapes, hasLength(1));
    expect(arcs.itemKeys, ['a', 'b']);
  });

  group('a ribbon', () {
    test('goes from its part of the arc of its source, in its color', () {
      final [links as ShapesMark, _, _] = layer(flows).build();
      final ribbon = links.shapes[0];

      // a → b: the first 2/8 of the turn, then the first 2/8 of b's arc.
      expect(ribbon.sublist(0, 4), [0, 0.9, 0.25, 0.9]);
      expect(links.colors![0], red.withValues(alpha: 0.5));
      expect(links.colors![1], blue.withValues(alpha: 0.5));
    });

    test('reaches its part of the arc of its target, after those before', () {
      final [links as ShapesMark, _, _] = layer(flows).build();
      // c → a ends on a, after the 2/8 a → b took.
      final ribbon = links.shapes[1];
      final angles = _anglesAtRadius(ribbon, 0.9);

      expect(angles, containsAll([closeTo(0.25, 1e-9), closeTo(0.375, 1e-9)]));
    });

    test('has the same number of points whatever its ends', () {
      final [links as ShapesMark, _, _] = layer([
        ...flows,
        // Between opposite arcs, and to itself.
        (from: 'a', to: 'c', value: 3),
        (from: 'b', to: 'b', value: 1),
      ]).build();

      expect(links.shapes.map((shape) => shape.length).toSet(), hasLength(1));
    });

    test('never goes around the circle, even around its middle', () {
      // Two arcs facing each other: the ribbon between them is as wide as
      // they are, and takes in the middle of the circle.
      final [links as ShapesMark, _, _] = layer(
        [(from: 'a', to: 'b', value: 1)],
        gap: 0.1,
      ).build();
      final ribbon = links.shapes.single;
      // It does go through the middle.
      expect(
        [for (var i = 1; i < ribbon.length; i += 2) ribbon[i]],
        contains(0),
      );
      final count = ribbon.length ~/ 2;

      for (var i = 0; i < count; i++) {
        final j = (i + 1) % count;
        final turn = (ribbon[j * 2] - ribbon[i * 2]).abs();
        // A large turn only in the middle, where it takes no room.
        final atMiddle = ribbon[i * 2 + 1] == 0 && ribbon[j * 2 + 1] == 0;
        expect(turn < 0.5 || atMiddle, isTrue, reason: 'from point $i to $j');
      }
    });

    test('goes through the middle without cutting a wedge out of itself', () {
      final [links as ShapesMark, _, _] = layer(
        [(from: 'a', to: 'b', value: 1)],
        gap: 0.1,
      ).build();
      final ribbon = links.shapes.single;
      final toMiddle = [
        for (var i = 1; i < ribbon.length; i += 2)
          if (ribbon[i] == 0) i ~/ 2,
      ].first;

      // Straight to the middle and back to the very point it left: the same
      // place, a turn away.
      final (before, after) = (toMiddle - 1, toMiddle + 2);
      expect(ribbon[after * 2 + 1], ribbon[before * 2 + 1]);
      expect((ribbon[after * 2] - ribbon[before * 2]).abs(), 1);
    });

    test('fades away when it does not touch the node in focus', () {
      final [links as ShapesMark, _, _] = layer(flows, focused: 'b').build();

      // a → b and b → c touch b; c → a does not.
      expect(links.colors!.map((color) => color.a), [
        closeTo(0.5, 0.01),
        closeTo(0.075, 0.01),
        closeTo(0.5, 0.01),
      ]);
    });
  });

  test('has a line in the legend per node', () {
    expect(
      layer(flows).legendEntries.map((entry) => (entry.label, entry.color)),
      [('a', red), ('b', green), ('c', blue)],
    );
  });

  test('an arc is hit with the name of its node, a ribbon with its link', () {
    final wheelLayer = layer(flows);
    final marks = wheelLayer.build();
    const plotArea = Rect.fromLTWH(0, 0, 200, 200);

    // On the ring, a quarter of the turn from the top: in a's arc.
    final arc = hitTestMarks(
      marks,
      const Offset(195, 100),
      wheel,
      plotArea,
      maxDistance: 24,
    )!;
    expect(wheelLayer.itemOfMark(arc.mark.key, arc.index), 'a');

    // Just inside the ring, at the start of the turn: the ribbon a → b.
    final ribbon = hitTestMarks(
      marks,
      const Offset(103, 15),
      wheel,
      plotArea,
      maxDistance: 24,
    )!;
    expect(ribbon.mark.key, wheelLayer.linksKey);
    expect(wheelLayer.itemOfMark(ribbon.mark.key, ribbon.index), flows[0]);
  });

  test('writes the name of each node outside its arc', () {
    final [_, _, names as TextMark] = layer(flows).build();
    expect(names.texts, ['a', 'b', 'c']);
    expect(names.outward, isTrue);
    expect(names.positions, [0.1875, 1, 0.5625, 1, 0.875, 1]);
  });

  test('a text written outward starts just beyond its position', () {
    const plotArea = Rect.fromLTWH(0, 0, 200, 200);
    final canvas = TestRecordingCanvas();
    paintMark(
      canvas,
      TextMark(
        key: 'names',
        // On the edge, a quarter of the turn from the top: on the right.
        positions: Float64List.fromList([0.25, 1]),
        texts: const ['a'],
        color: red,
        outward: true,
      ),
      wheel,
      plotArea,
    );

    final [paragraph] = canvas.invocations
        .where((call) => call.invocation.memberName == #drawParagraph)
        .toList();
    final topLeft = paragraph.invocation.positionalArguments[1] as Offset;
    // Its left side 4 pixels beyond the edge, at 200, its middle at the
    // height of the center.
    expect(topLeft.dx, closeTo(204, 1e-6));
    expect(topLeft.dy, lessThan(100));
  });
}

/// The angles of the points of [shape] at [radius].
List<double> _anglesAtRadius(Float64List shape, double radius) => [
      for (var i = 0; i < shape.length; i += 2)
        if ((shape[i + 1] - radius).abs() < 1e-9)
          shape[i] - shape[i].floorToDouble(),
    ];
