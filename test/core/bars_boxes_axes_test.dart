import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

void main() {
  const black = Color(0xFF000000);
  const red = Color(0xFFFF0000);

  RectsMark rectsOf(ChartLayer layer) =>
      layer.build().whereType<RectsMark>().first;

  test('a horizontal bar goes along x, centered on its y', () {
    final rects = rectsOf(
      const BarLayer(
        key: 'b',
        x: [3],
        y: [2],
        width: 0.5,
        color: black,
        horizontal: true,
      ),
    );

    expect(rects.corners, [0, 1.75, 3, 2.25]);
  });

  test('floating bars start where they are told to', () {
    final rects = rectsOf(
      const BarLayer(
        key: 'b',
        x: [1, 2],
        y: [4, 5],
        baselines: [3, 1],
        color: black,
      ),
    );

    expect([rects.corners[1], rects.corners[5]], [3, 1]);
  });

  test('each bar can have its own color', () {
    final rects = rectsOf(
      const BarLayer(
        key: 'b',
        x: [1, 2],
        y: [4, 5],
        color: black,
        colors: [red, black],
      ),
    );

    expect([rects.colorAt(0), rects.colorAt(1)], [red, black]);
  });

  test('a box plot takes the stats it is given, standing or lying', () {
    const stats = [
      (low: 1.0, q1: 2.0, median: 3.0, q3: 4.0, high: 6.0, outliers: [9.0]),
    ];
    const standing = BoxPlotLayer.fromStats(
      key: 'b',
      x: [5],
      stats: stats,
      color: black,
      width: 1,
    );
    const lying = BoxPlotLayer.fromStats(
      key: 'b',
      x: [5],
      stats: stats,
      color: black,
      width: 1,
      horizontal: true,
    );

    expect(rectsOf(standing).corners, [4.5, 2, 5.5, 4]);
    expect(rectsOf(lying).corners, [2, 4.5, 4, 5.5]);
    final outliers = lying.build().whereType<PointsMark>().first;
    expect(outliers.positions, [9, 5]);
  });

  test('the top and right axes need room above and right of the plot', () {
    const coord = Cartesian(x: LinearScale(0, 10), y: LinearScale(0, 10));

    final top = const CartesianAxis.top(title: 'Share').measure(coord);
    final right = const CartesianAxis.right().measure(coord);

    expect(top.top, greaterThan(0));
    expect(top.bottom, 0);
    expect(right.right, greaterThan(0));
    expect(right.left, 0);
  });

  testWidgets('the top axis line is drawn along the top edge of the plot',
      (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          child: SizedBox(
            width: 300,
            height: 200,
            child: Chart(
              coord: Cartesian(x: LinearScale(0, 10), y: LinearScale(0, 10)),
              axes: [
                CartesianAxis.top(
                  tickValues: [0, 5, 10],
                  formatLabel: _percent,
                ),
              ],
              layers: [],
            ),
          ),
        ),
      ),
    );
    final chart = tester.renderObject(find.byType(Chart));

    expect(
      chart,
      paints
        ..something((method, arguments) {
          if (method != #drawPath) return false;
          final bounds = (arguments[0] as Path).getBounds();
          // Room for the labels above: the line is below the chart's edge.
          return bounds.height == 0 &&
              bounds.top > 0 &&
              bounds.top < 30 &&
              bounds.width > 200;
        }),
    );
    expect(
        chart,
        paints
          ..paragraph()
          ..paragraph()
          ..paragraph());
  });

  testWidgets('a diamond point is a filled path', (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Chart(
          coord: Cartesian(x: LinearScale(0, 10), y: LinearScale(0, 10)),
          layers: [
            ScatterLayer(
              key: 'm',
              x: [5],
              y: [5],
              color: black,
              shape: PointShape.diamond,
            ),
          ],
        ),
      ),
    );

    expect(
      tester.renderObject(find.byType(Chart)),
      paints..path(style: PaintingStyle.fill, color: black),
    );
  });
}

String _percent(double tick) => '${tick * 10}%';
