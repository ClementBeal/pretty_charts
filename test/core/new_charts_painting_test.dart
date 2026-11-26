import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

/// Each new chart drawn in a chart of 300×200, and pointed at in a grid of
/// places: nothing throws, and a tooltip shows up somewhere.
void main() {
  const blue = Color(0xFF1F77B4);
  const unit = Cartesian(x: LinearScale(0, 1), y: LinearScale(0, 1));
  const polar = Polar(angle: LinearScale(0, 1), radius: LinearScale(0, 1));
  final auto = Cartesian(x: LinearScale.auto(), y: LinearScale.auto());

  final charts = <String, (Coord, List<ChartLayer>)>{
    'density': (
      auto,
      [
        const DensityLayer(key: 'd', values: [1, 2, 2, 3, 5], color: blue),
      ],
    ),
    'violin': (
      auto,
      [
        const ViolinLayer(
          key: 'v',
          x: [0, 1],
          samples: [
            [1, 2, 2, 3, 5],
            [2, 3, 3, 4],
          ],
          color: blue,
        ),
      ],
    ),
    'candlestick': (
      auto,
      [
        const CandlestickLayer(
          key: 'c',
          x: [0, 1, 2],
          open: [1, 2, 1.5],
          high: [2.5, 2.2, 2],
          low: [0.5, 1.2, 1],
          close: [2, 1.5, 1.8],
        ),
      ],
    ),
    'sunburst': (
      polar,
      [
        const SunburstLayer(
          key: 's',
          values: [3, 1],
          names: ['a', 'b'],
          colors: [blue, Color(0xFFFF7F0E)],
        ),
      ],
    ),
    'sankey': (
      unit,
      [
        SankeyLayer(
          key: 'k',
          from: const ['a', 'a', 'b'],
          to: const ['b', 'c', 'c'],
          values: const [2, 1, 2],
          color: (_) => blue,
        ),
      ],
    ),
    'histogram 2D': (
      auto,
      [
        const Histogram2DLayer(
          key: 'h',
          x: [0, 1, 1, 2],
          y: [0, 1, 1, 2],
          xBinCount: 2,
          yBinCount: 2,
        ),
      ],
    ),
    'hexbin': (
      auto,
      [
        const HexbinLayer(key: 'h', x: [0, 1, 1, 2], y: [0, 1, 1, 2]),
      ],
    ),
    'quiver': (
      auto,
      [
        QuiverLayer.function(
          (x, y) => (-y, x),
          key: 'q',
          x: (min: -1, max: 1),
          y: (min: -1, max: 1),
          colorScale: ColorScale.viridis,
        ),
      ],
    ),
    'streamlines': (
      auto,
      [
        StreamlineLayer.function(
          (x, y) => (-y, x),
          key: 's',
          x: (min: -1, max: 1),
          y: (min: -1, max: 1),
        ),
      ],
    ),
    'gauge': (
      polar,
      [
        const GaugeLayer(key: 'g', value: 70, color: blue, needle: true),
      ],
    ),
    'funnel': (
      auto,
      [
        const FunnelLayer(
          key: 'f',
          values: [10, 6, 2],
          names: ['a', 'b', 'c'],
          colors: [blue],
        ),
      ],
    ),
    'calendar': (
      Cartesian(
        x: TimeScale.auto(),
        y: CategoryScale(CalendarHeatmapLayer.weekdays),
      ),
      [
        CalendarHeatmapLayer(
          key: 'c',
          dates: [for (var day = 1; day <= 30; day++) DateTime(2026, 11, day)],
          values: [for (var day = 1; day <= 30; day++) day.toDouble()],
        ),
      ],
    ),
  };

  for (final MapEntry(key: name, value: (coord, layers)) in charts.entries) {
    testWidgets('draws and points at a $name', (tester) async {
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 300,
              height: 200,
              child: Chart(
                coord: coord,
                layers: layers,
                tooltipBuilder: (context, hit) => Text('hit ${hit.layerKey}'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      var hits = 0;
      for (var x = 10.0; x < 300; x += 20) {
        for (var y = 10.0; y < 200; y += 20) {
          await mouse.moveTo(Offset(x, y));
          await tester.pump();
          if (find.textContaining('hit ').evaluate().isNotEmpty) hits++;
        }
      }
      await mouse.removePointer();
      expect(tester.takeException(), isNull);
      expect(hits, greaterThan(0));
    });
  }
}
