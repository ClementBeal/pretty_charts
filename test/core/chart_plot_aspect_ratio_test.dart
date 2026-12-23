import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

void main() {
  Future<Rect> plotAreaOf(WidgetTester tester, Size size, double? ratio) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox.fromSize(
            size: size,
            child: Chart(
              coord:
                  const Cartesian(x: LinearScale(0, 1), y: LinearScale(0, 1)),
              axes: const [
                CartesianAxis.bottom(title: 'x'),
                CartesianAxis.left(title: 'y'),
              ],
              layers: const [],
              plotAspectRatio: ratio,
            ),
          ),
        ),
      ),
    );
    return tester.allRenderObjects.whereType<RenderChart>().first.plotArea;
  }

  for (final size in const [Size(400, 200), Size(200, 400)]) {
    testWidgets('the plot keeps its proportions in the middle of $size',
        (tester) async {
      final free = await plotAreaOf(tester, size, null);
      final square = await plotAreaOf(tester, size, 1);

      expect(square.width, moreOrLessEquals(square.height));
      expect(square.width, moreOrLessEquals(free.shortestSide));
      expect(square.center, offsetMoreOrLessEquals(free.center));
    });
  }

  testWidgets('no room left for the plot: nothing is drawn, without error',
      (tester) async {
    await plotAreaOf(tester, const Size(10, 10), 1);
    expect(tester.takeException(), isNull);
  });
}
