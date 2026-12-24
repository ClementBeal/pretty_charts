import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

void main() {
  const red = Color(0xFFFF0000);

  /// A 200×100 chart showing 0..10 on both axes: (5, 5) is at the pixel
  /// (100, 50), and a bar covers x 7 to 9 up to y 5.
  Widget chart({
    ValueChanged<ChartHit?>? onHovered,
    ValueChanged<ChartHit?>? onSelected,
    bool interactive = false,
    double pointY = 5,
  }) =>
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 200,
            height: 100,
            child: Chart(
              coord: const Cartesian(
                x: LinearScale(0, 10),
                y: LinearScale(0, 10),
              ),
              layers: [
                ScatterLayer(
                  key: 'points',
                  x: const [5],
                  y: [pointY],
                  color: red,
                ),
                const BarLayer(
                  key: 'bars',
                  x: [8],
                  y: [5],
                  width: 2,
                  color: red,
                ),
              ],
              tooltipBuilder: (context, hit) =>
                  Text('${hit.layerKey} #${hit.index}: ${hit.x}, ${hit.y}'),
              onHovered: onHovered,
              onSelected: onSelected,
              interactive: interactive,
            ),
          ),
        ),
      );

  testWidgets('shows a tooltip for the point under the mouse', (tester) async {
    await tester.pumpWidget(chart());
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(100, 90));
    await tester.pump();
    // 40 pixels from the point: too far.
    expect(find.textContaining('points'), findsNothing);

    // A few pixels away is close enough.
    await mouse.moveTo(const Offset(105, 47));
    await tester.pump();
    expect(find.text('points #0: 5.0, 5.0'), findsOneWidget);

    await mouse.moveTo(const Offset(150, 90));
    await tester.pump();
    expect(find.text('bars #0: 8.0, 5.0'), findsOneWidget);

    await mouse.removePointer();
  });

  testWidgets('keeps the tooltip when built again, unless the data changed',
      (tester) async {
    await tester.pumpWidget(chart());
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(100, 50));
    await mouse.moveTo(const Offset(101, 50));
    await tester.pump();

    await tester.pumpWidget(chart());
    expect(find.text('points #0: 5.0, 5.0'), findsOneWidget);

    await tester.pumpWidget(chart(pointY: 9));
    await tester.pumpAndSettle();
    expect(find.textContaining('points'), findsNothing);

    await mouse.removePointer();
  });

  testWidgets('tells once which item the mouse comes over, and when it leaves',
      (tester) async {
    final hovered = <ChartHit?>[];
    await tester.pumpWidget(chart(onHovered: hovered.add));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(30, 20));
    for (final position in const [
      Offset(100, 50),
      Offset(102, 50),
      Offset(150, 90),
      Offset(300, 300),
    ]) {
      await mouse.moveTo(position);
      await tester.pump();
    }
    await mouse.removePointer();

    expect(hovered.map((hit) => hit?.layerKey), ['points', 'bars', null]);
  });

  testWidgets('tells which item is tapped, or that none is', (tester) async {
    final selected = <ChartHit?>[];
    await tester.pumpWidget(chart(onSelected: selected.add));

    await tester.tapAt(const Offset(100, 50));
    await tester.tapAt(const Offset(30, 20));

    expect(selected.map((hit) => hit?.layerKey), ['points', null]);
  });

  testWidgets(
      'tells which item is tapped at once, even when a double-tap would '
      'reset the zoom', (tester) async {
    final selected = <ChartHit?>[];
    await tester.pumpWidget(chart(onSelected: selected.add, interactive: true));

    final finger = await tester.startGesture(const Offset(100, 50));
    await finger.up();

    expect(selected.map((hit) => hit?.layerKey), ['points']);
    // Let the double-tap detector give up waiting for a second tap.
    await tester.pump(kDoubleTapTimeout);
  });

  testWidgets('a drag is not a tap', (tester) async {
    final selected = <ChartHit?>[];
    await tester.pumpWidget(chart(onSelected: selected.add, interactive: true));

    await tester.dragFrom(const Offset(100, 50), const Offset(40, 0));
    await tester.pumpAndSettle();

    expect(selected, isEmpty);
  });

  testWidgets('gives back the item a point comes from', (tester) async {
    final measures = [(name: 'first', value: 5.0)];
    final selected = <ChartHit?>[];
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 200,
            height: 100,
            child: Chart(
              coord: const Cartesian(
                x: LinearScale(0, 10),
                y: LinearScale(0, 10),
              ),
              layers: [
                ScatterLayer.from(
                  measures,
                  key: 'measures',
                  x: (measure) => measure.value,
                  y: (measure) => measure.value,
                  color: red,
                ),
              ],
              onSelected: selected.add,
            ),
          ),
        ),
      ),
    );

    await tester.tapAt(const Offset(100, 50));

    expect(selected.single?.item, measures.single);
  });

  testWidgets('leaves out the values it cannot place', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Chart(
          coord: Cartesian(x: LinearScale(0, 10), y: LogScale(1, 100)),
          layers: [
            ScatterLayer(
              key: 'points',
              x: [1, 2, 3, 4],
              y: [10, 0, double.nan, 50],
              color: red,
            ),
            LineLayer(
              key: 'line',
              x: [1, 2, 3, 4],
              y: [10, 0, double.nan, 50],
              color: red,
            ),
          ],
        ),
      ),
    );

    // 0 and NaN have no place on a log scale: 2 points out of 4.
    expect(
      find.byType(Chart),
      paints
        ..something((method, arguments) {
          if (method != #drawRawPoints) return false;
          expect(arguments[1] as Float32List, hasLength(2 * 2));
          return true;
        }),
    );
    expect(tester.takeException(), isNull);
  });
}
