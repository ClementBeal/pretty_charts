import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

bool _rawPoints(Symbol method, List<dynamic> arguments) =>
    method == #drawRawPoints;

void main() {
  const coord = Cartesian(x: LinearScale(0, 10), y: LinearScale(0, 10));
  const black = Color(0xFF000000);

  Future<RenderObject> pumpChart(
    WidgetTester tester,
    List<ChartLayer> layers, {
    List<ChartAxis> axes = const [],
  }) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          child: SizedBox(
            width: 300,
            height: 200,
            child: Chart(coord: coord, axes: axes, layers: layers),
          ),
        ),
      ),
    );
    return tester.renderObject(find.byType(Chart));
  }

  /// The length of the first path drawn.
  double drawnLength(RenderObject chart) {
    var length = -1.0;
    expect(
      chart,
      paints
        ..something((method, arguments) {
          if (method != #drawPath) return false;
          length = (arguments[0] as Path)
              .computeMetrics()
              .fold(0.0, (sum, m) => sum + m.length);
          return true;
        }),
    );
    return length;
  }

  testWidgets('a dashed line draws only its dashes', (tester) async {
    final solid = drawnLength(await pumpChart(tester, [
      const LineLayer(key: 'a', x: [0, 10], y: [5, 5], color: black),
    ]));
    final dashed = drawnLength(await pumpChart(tester, [
      const LineLayer(
        key: 'a',
        x: [0, 10],
        y: [5, 5],
        color: black,
        dash: [6, 4],
      ),
    ]));

    expect(solid, closeTo(300, 1));
    expect(dashed, closeTo(solid * 0.6, 6));
  });

  testWidgets('crosses and squares are drawn as paths, discs as points',
      (tester) async {
    for (final shape in [PointShape.cross, PointShape.square]) {
      final chart = await pumpChart(tester, [
        ScatterLayer(
          key: 'p',
          x: const [2, 6],
          y: const [3, 7],
          color: black,
          shape: shape,
        ),
      ]);
      expect(chart, paints..path());
      expect(chart, isNot(paints..something(_rawPoints)));
    }

    final chart = await pumpChart(tester, [
      const ScatterLayer(key: 'p', x: [2, 6], y: [3, 7], color: black),
    ]);
    expect(chart, paints..something(_rawPoints));
  });

  testWidgets('texts covering one another are left out unless keepAll',
      (tester) async {
    TextLayer layer({required bool keepAll}) => TextLayer(
          key: 't',
          x: const [5, 5],
          y: const [5, 5],
          text: const ['first', 'second'],
          color: black,
          keepAll: keepAll,
        );

    final left = await pumpChart(tester, [layer(keepAll: false)]);
    expect(left, paints..paragraph());
    expect(
        left,
        isNot(paints
          ..paragraph()
          ..paragraph()));

    final kept = await pumpChart(tester, [layer(keepAll: true)]);
    expect(
        kept,
        paints
          ..paragraph()
          ..paragraph());
  });

  testWidgets('tickValues puts a label on each given tick within the scale',
      (tester) async {
    final chart = await pumpChart(
      tester,
      const [],
      axes: const [
        CartesianAxis.bottom(tickValues: [0, 3, 7, 10, 25]),
      ],
    );

    expect(
        chart,
        paints
          ..paragraph()
          ..paragraph()
          ..paragraph()
          ..paragraph());
    expect(
      chart,
      isNot(paints
        ..paragraph()
        ..paragraph()
        ..paragraph()
        ..paragraph()
        ..paragraph()),
    );
  });
}
