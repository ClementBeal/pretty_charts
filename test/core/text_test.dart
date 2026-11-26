import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts_next.dart';
import 'package:pretty_charts/src/core/mark_painting.dart';
import 'package:pretty_charts/src/core/marks_transition.dart';

void main() {
  const black = Color(0xFF000000);

  TextMark texts(List<String> texts, List<double> positions) => TextMark(
        key: 'texts',
        positions: Float64List.fromList(positions),
        texts: texts,
        color: black,
      );

  test('a TextLayer writes a text at each point', () {
    final [mark as TextMark] = TextLayer.from(
      const [(name: 'Clay', x: 20.0, y: 60.0), (name: 'Silt', x: 80.0, y: 5.0)],
      key: 'names',
      x: (item) => item.x,
      y: (item) => item.y,
      text: (item) => item.name,
      color: black,
    ).build();

    expect(mark.texts, ['Clay', 'Silt']);
    expect(mark.positions, [20, 60, 80, 5]);
  });

  group('MarksTransition', () {
    test('moves each text to the same text', () {
      final transition = MarksTransition(
        [
          texts(['a', 'b'], [0, 0, 10, 10]),
        ],
        [
          texts(['b', 'a'], [20, 20, 30, 30]),
        ],
      );

      final halfway = transition.at(0.5).single as TextMark;

      expect(halfway.texts, ['b', 'a']);
      // b from (10, 10) to (20, 20), a from (0, 0) to (30, 30).
      expect(halfway.positions, [15, 15, 15, 15]);
      expect(halfway.fontSizes, [12, 12]);
    });

    test('moves a text whose words change to the next one, in order', () {
      final transition = MarksTransition(
        [
          texts(['30 %'], [0, 0]),
        ],
        [
          texts(['40 %'], [10, 0]),
        ],
      );

      final halfway = transition.at(0.5).single as TextMark;

      expect(halfway.texts, ['40 %']);
      expect(halfway.positions, [5, 0]);
    });

    test('grows a new text from nothing and shrinks one that leaves', () {
      final transition = MarksTransition(
        [
          texts(['a', 'gone'], [0, 0, 5, 5]),
        ],
        [
          texts(['a'], [0, 0]),
        ],
      );

      final halfway = transition.at(0.5).single as TextMark;

      expect(halfway.texts, ['a', 'gone']);
      expect(halfway.positions, [0, 0, 5, 5]);
      expect(halfway.fontSizes, [12, 6]);
      expect(transition.at(1).single, isA<TextMark>());
    });

    test('never turns a text into another kind of mark', () {
      final transition = MarksTransition(
        [
          texts(['a'], [0, 0]),
        ],
        [
          RectsMark(
            key: 'texts',
            corners: Float64List.fromList([0, 0, 1, 1]),
            color: black,
          ),
        ],
      );

      final marks = transition.at(0.5);

      // The text shrinks while the bar grows.
      expect(marks.whereType<TextMark>().single.fontSizes, [6]);
      expect(marks.whereType<TextMark>(), hasLength(1));
    });
  });

  group('painting', () {
    const coord = Cartesian(x: LinearScale(0, 10), y: LinearScale(0, 10));
    const plotArea = Rect.fromLTWH(0, 0, 100, 100);

    int paragraphsPainted(TextMark mark) {
      final canvas = TestRecordingCanvas();
      paintMark(canvas, mark, coord, plotArea);
      return canvas.invocations
          .where((call) => call.invocation.memberName == #drawParagraph)
          .length;
    }

    test('leaves out a text that would cover another one', () {
      expect(paragraphsPainted(texts(['a', 'b'], [5, 5, 5, 5])), 1);
      expect(paragraphsPainted(texts(['a', 'b'], [2, 2, 8, 8])), 2);
    });

    test('is never hit by the pointer', () {
      expect(
        hitTestMarks(
          [
            texts(['a'], [5, 5]),
          ],
          const Offset(50, 50),
          coord,
          plotArea,
          maxDistance: 24,
        ),
        isNull,
      );
    });
  });

  testWidgets('texts do not change the automatic scales', (tester) async {
    Widget chart(List<ChartLayer> layers) => Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 200,
            height: 100,
            child: Chart(
              coord: Cartesian(x: LinearScale.auto(), y: LinearScale.auto()),
              layers: layers,
            ),
          ),
        );
    const points = ScatterLayer(key: 'p', x: [0, 10], y: [0, 10], color: black);

    await tester.pumpWidget(chart(const [points]));
    final alone = tester
        .renderObject<RenderChart>(find.byType(Chart))
        .fitToData(Cartesian(x: LinearScale.auto(), y: LinearScale.auto()));

    await tester.pumpWidget(chart(const [
      points,
      TextLayer(key: 't', x: [100], y: [100], text: ['far'], color: black),
    ]));
    await tester.pumpAndSettle();
    final withText = tester
        .renderObject<RenderChart>(find.byType(Chart))
        .fitToData(Cartesian(x: LinearScale.auto(), y: LinearScale.auto()));

    expect(withText, alone);
  });
}
