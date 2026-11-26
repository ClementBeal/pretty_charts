import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts_next.dart';
import 'package:pretty_charts/src/core/mark_painting.dart';
import 'package:pretty_charts/src/core/marks_transition.dart';

void main() {
  const red = Color(0xFFFF0000);
  const green = Color(0xFF00FF00);
  const blue = Color(0xFF0000FF);
  const pie = Polar(angle: LinearScale(0, 1), radius: LinearScale(0, 1));

  PieLayer<Object> layer(
    List<double> values, {
    List<String> names = const ['a', 'b', 'c'],
    double hole = 0,
  }) =>
      PieLayer(
        key: 'pie',
        values: values,
        names: names,
        // Each slice its color, whatever its place.
        colors: [
          for (final name in names)
            const {'a': red, 'b': green, 'c': blue}[name]!,
        ],
        hole: hole,
        label: (name, value, share) => '$name ${(share * 100).round()} %',
      );

  test('gives each value its share of the turn, from the hole to the edge', () {
    final [slices as RectsMark, _] = layer([1, 2, 1], hole: 0.5).build();

    expect(
        slices.corners, [0, 0.5, 0.25, 1, 0.25, 0.5, 0.75, 1, 0.75, 0.5, 1, 1]);
    expect(slices.colors, [red, green, blue]);
    expect(slices.itemKeys, ['a', 'b', 'c']);
  });

  test('writes a text in the middle of each slice, not of an empty one', () {
    final [_, labels as TextMark] = layer([1, 0, 3]).build();

    expect(labels.texts, ['a 25 %', 'c 75 %']);
    expect(labels.positions, [0.125, 0.5, 0.625, 0.5]);
  });

  test('has a line in the legend per slice', () {
    expect(
      layer([1, 2, 1]).legendEntries.map((entry) => entry.label),
      ['a', 'b', 'c'],
    );
  });

  test('a slice is hit, in its own color', () {
    const plotArea = Rect.fromLTWH(0, 0, 200, 200);
    // The second half of the turn: below the center, to the left.
    final hit = hitTestMarks(
      layer([1, 1], names: ['a', 'b']).build(),
      const Offset(60, 140),
      pie,
      plotArea,
      maxDistance: 24,
    );

    expect(hit?.index, 1);
    expect(hit?.color, green);
  });

  test('a slice pulled out moves along its middle, and is hit there', () {
    const plotArea = Rect.fromLTWH(0, 0, 200, 200);
    final pulled = const PieLayer<Object>(
      key: 'pie',
      values: [1, 1],
      names: ['a', 'b'],
      colors: [red, green],
      pulledOut: {'b'},
      pullDistance: 20,
    ).build();
    final [slices as RectsMark] = pulled;

    expect(slices.pulls, [0, 20]);
    // b, the second half of the turn, is on the left: pulled 20 pixels to
    // the left, beyond the circle, leaving a gap left of the center.
    final beyond = hitTestMarks(
      pulled,
      const Offset(-30, 100),
      pie,
      plotArea.inflate(20),
      maxDistance: 0,
    );
    expect(beyond?.index, 1);
    final gap = hitTestMarks(
      pulled,
      const Offset(95, 100),
      pie,
      plotArea.inflate(20),
      maxDistance: 0,
    );
    expect(gap, isNull);
  });

  test('leaves out the text of a slice too thin for it', () {
    // A ring 150 pixels thick: wide enough for 'a 50 %'.
    const plotArea = Rect.fromLTWH(0, 0, 600, 600);
    final canvas = TestRecordingCanvas();
    final [_, labels as TextMark] = layer([1, 0.001, 1], hole: 0.5).build();

    expect(labels.bounds, hasLength(12));
    paintMark(canvas, labels, pie, plotArea);

    expect(
      canvas.invocations
          .where((call) => call.invocation.memberName == #drawParagraph),
      hasLength(2),
    );
  });

  group('MarksTransition', () {
    test('moves each slice to the slice of the same name', () {
      final [from, _] = layer([1, 1, 2]).build();
      final [to, _] = layer([2, 1, 1], names: ['c', 'b', 'a']).build();

      final halfway = MarksTransition([from], [to]).at(0.5).single as RectsMark;

      // c from 0.5..1 to 0..0.5, b from 0.25..0.5 to 0.5..0.75, a from
      // 0..0.25 to 0.75..1.
      expect(
        halfway.corners,
        [0.25, 0, 0.75, 1, 0.375, 0, 0.625, 1, 0.375, 0, 0.625, 1],
      );
      expect(halfway.colors, [blue, green, red]);
    });

    test('grows a new slice from nothing between its neighbors', () {
      final [from, _] = layer([1, 1], names: ['a', 'c']).build();
      final [to, _] = layer([1, 2, 1]).build();

      final start = MarksTransition([from], [to]).at(0).single as RectsMark;

      // b starts with no width where a ends.
      expect(start.corners.sublist(4, 8), [0.5, 0, 0.5, 1]);
      expect(start.colorAt(1), green);
    });

    test('shrinks a slice that leaves where it is', () {
      final [from, _] = layer([1, 2, 1]).build();
      final [to, _] = layer([1, 1], names: ['a', 'c']).build();

      final transition = MarksTransition([from], [to]);
      final end = transition.at(0.999).single as RectsMark;

      expect(end.corners, hasLength(12));
      expect(end.corners[6] - end.corners[4], lessThan(0.01));
      expect(transition.at(1).single, same(to));
    });
  });

  test('keeps the colors of the items while morphing into another kind', () {
    final rects = RectsMark(
      key: 'r',
      corners: Float64List.fromList([0, 0, 1, 1, 1, 0, 2, 1]),
      color: red,
      colors: const [red, blue],
    );
    final points = PointsMark(
      key: 'r',
      positions: Float64List.fromList([0.5, 1, 1.5, 1, 2, 1]),
      color: green,
    );

    final start = MarksTransition([rects], [points]).at(0).single as ShapesMark;

    // Three points from two bars: the first two from the first bar.
    expect([for (var i = 0; i < 3; i++) start.colorAt(i)], [red, red, blue]);
  });

  testWidgets('a slice is pointed at, with its item', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 200,
            height: 200,
            child: Chart(
              coord: pie,
              layers: [
                PieLayer.from(
                  const [
                    (name: 'rent', amount: 3.0),
                    (name: 'food', amount: 1.0)
                  ],
                  key: 'budget',
                  value: (expense) => expense.amount,
                  name: (expense) => expense.name,
                  color: (expense) => expense.name == 'rent' ? red : green,
                ),
              ],
              tooltipBuilder: (context, hit) =>
                  Text((hit.item! as ({String name, double amount})).name),
            ),
          ),
        ),
      ),
    );

    // Food is the last quarter of the turn: up and left of the center.
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(
      const Offset(100, 100) + Offset.fromDirection(-pi * 3 / 4, 60),
    );
    await tester.pump();
    expect(find.text('food'), findsOneWidget);
    await mouse.removePointer();
  });
}
