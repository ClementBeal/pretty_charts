import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

void main() {
  const red = Color(0xFFFF0000);

  testWidgets('lists the layers that have a label', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: ChartLegend(
          layers: [
            LineLayer(key: 'a', x: [0], y: [0], color: red, label: 'Trend'),
            ScatterLayer(key: 'b', x: [0], y: [0], color: red),
            BarLayer(key: 'c', x: [0], y: [0], color: red, label: 'Rain'),
          ],
        ),
      ),
    );

    expect(find.text('Trend'), findsOneWidget);
    expect(find.text('Rain'), findsOneWidget);
    expect(find.byType(Row), findsNWidgets(2));
  });

  testWidgets('wraps a label wider than the legend', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          child: SizedBox(
            width: 120,
            child: ChartLegend(
              layers: [
                LineLayer(
                  key: 'a',
                  x: [0],
                  y: [0],
                  color: red,
                  label: 'Limit of the experimental domain',
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });
}
