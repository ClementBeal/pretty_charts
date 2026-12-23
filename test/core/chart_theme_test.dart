import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

void main() {
  Future<RenderObject> pumpChart(WidgetTester tester, ChartTheme theme) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 300,
          height: 200,
          child: Chart(
            coord:
                const Cartesian(x: LinearScale(0, 10), y: LinearScale(0, 10)),
            axes: const [
              CartesianAxis.bottom(),
              CartesianAxis.left(grid: true)
            ],
            layers: const [],
            theme: theme,
          ),
        ),
      ),
    );
    return tester.renderObject(find.byType(Chart));
  }

  PaintPatternPredicate pathOf(Color color) => (method, arguments) =>
      method == #drawPath &&
      (arguments[1] as Paint).color.toARGB32() == color.toARGB32();

  for (final (name, theme) in [
    ('light', ChartTheme.light),
    ('dark', ChartTheme.dark),
  ]) {
    testWidgets('the $name theme colors the axis line and the grid',
        (tester) async {
      final chart = await pumpChart(tester, theme);

      expect(chart, paints..something(pathOf(theme.axis)));
      expect(chart, paints..something(pathOf(theme.grid)));
    });
  }
}
