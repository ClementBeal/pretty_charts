import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts.dart';

/// How values spread, on a made-up survey of the hours people sleep, and of
/// where thousands of points crowd:
/// - violins of the hours of sleep by age group, with their medians and
///   quartiles;
/// - the densities of the same groups, on top of each other;
/// - thousands of points around two centers, binned in hexagons or in
///   squares: the bins split and merge;
/// - "New sample": every chart moves to new data;
/// - hover a violin, a curve or a bin for its values.
class DistributionsScreen extends StatefulWidget {
  const DistributionsScreen({super.key});

  @override
  State<DistributionsScreen> createState() => _DistributionsScreenState();
}

class _DistributionsScreenState extends State<DistributionsScreen> {
  static const _groups = [
    ('Teens', 9.0, Color(0xFF1F77B4)),
    ('Adults', 7.2, Color(0xFFFF7F0E)),
    ('Parents', 6.3, Color(0xFF2CA02C)),
    ('Seniors', 6.8, Color(0xFFD62728)),
  ];

  final _random = math.Random(7);
  var _hexagons = true;
  late var _sample = _newSample();

  /// A number around 0, most often between -1 and 1.
  double _gaussian() =>
      math.sqrt(-2 * math.log(1 - _random.nextDouble())) *
      math.cos(2 * math.pi * _random.nextDouble());

  ({List<List<double>> sleep, List<double> x, List<double> y}) _newSample() {
    final x = <double>[];
    final y = <double>[];
    for (var i = 0; i < 3000; i++) {
      // Two crowds, one larger and more spread out.
      final first = _random.nextDouble() < 0.65;
      x.add((first ? 2 : 6) + (first ? 1.4 : 0.9) * _gaussian());
      y.add((first ? 3 : 7) + (first ? 1.2 : 0.8) * _gaussian());
    }
    return (
      sleep: [
        for (final (name, mean, _) in _groups)
          [
            for (var i = 0; i < 200; i++)
              // Parents sleep either well or badly: two peaks.
              name == 'Parents' && _random.nextBool()
                  ? 4.8 + 0.6 * _gaussian()
                  : mean + 0.9 * _gaussian(),
          ],
      ],
      x: x,
      y: y,
    );
  }

  static Widget _tooltip(BuildContext context, ChartHit hit) =>
      Text(switch (hit.item) {
        final BoxStats box =>
          'Median ${box.median.toStringAsFixed(1)} h\n'
              'Quartiles ${box.q1.toStringAsFixed(1)} to '
              '${box.q3.toStringAsFixed(1)} h',
        (x: final double x, y: final double y, count: final int count) =>
          '$count points around ${x.toStringAsFixed(1)}, '
              '${y.toStringAsFixed(1)}',
        (x: final DataRange x, y: final DataRange y, count: final int count) =>
          '$count points from ${x.min} to ${x.max}, ${y.min} to ${y.max}',
        _ =>
          '${hit.layerKey}: ${hit.y.toStringAsFixed(3)} '
              'at ${hit.x.toStringAsFixed(1)} h',
      });

  Widget _panel(String title, Widget chart) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      Expanded(child: chart),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final sample = _sample;
    final groups = CategoryScale([for (final (name, _, _) in _groups) name]);
    const transition = ChartTransition(duration: Duration(milliseconds: 700));
    final densities = [
      for (final (i, (name, _, color)) in _groups.indexed)
        DensityLayer(
          key: name,
          label: name,
          values: sample.sleep[i],
          color: color,
        ),
    ];

    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: () => setState(() => _sample = _newSample()),
                icon: const Icon(Icons.shuffle),
                label: const Text('New sample'),
              ),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('Hexagons')),
                  ButtonSegment(value: false, label: Text('Squares')),
                ],
                selected: {_hexagons},
                showSelectedIcon: false,
                onSelectionChanged: (selected) =>
                    setState(() => _hexagons = selected.single),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: _panel(
                    'Hours of sleep by age group',
                    Chart(
                      transition: transition,
                      coord: Cartesian(x: groups, y: LinearScale.auto()),
                      axes: const [
                        CartesianAxis.bottom(),
                        CartesianAxis.left(title: 'Hours', grid: true),
                      ],
                      tooltipBuilder: _tooltip,
                      layers: [
                        for (final (i, (name, _, color)) in _groups.indexed)
                          ViolinLayer(
                            key: name,
                            x: [groups.valueOf(name)],
                            samples: [sample.sleep[i]],
                            color: color,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: _panel(
                    'Their densities',
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ChartLegend(layers: densities),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Chart(
                            transition: transition,
                            coord: Cartesian(
                              x: LinearScale.auto(),
                              y: LinearScale.auto(includeZero: true),
                            ),
                            axes: const [
                              CartesianAxis.bottom(title: 'Hours'),
                              CartesianAxis.left(grid: true),
                            ],
                            tooltipBuilder: _tooltip,
                            layers: densities,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Expanded(
            child: _panel(
              '3,000 points, binned',
              LayoutBuilder(
                builder: (context, constraints) {
                  final ChartLayer bins = _hexagons
                      ? HexbinLayer(
                          key: 'bins',
                          x: sample.x,
                          y: sample.y,
                          gridSize: 30,
                          // About the plot: the room left by the color
                          // bar and the axes.
                          aspectRatio:
                              (constraints.maxWidth - 60) /
                              (constraints.maxHeight - 90),
                          colorScale: ColorScale.magma,
                        )
                      : Histogram2DLayer(
                          key: 'bins',
                          x: sample.x,
                          y: sample.y,
                          xBinCount: 30,
                          yBinCount: 15,
                          colorScale: ColorScale.magma,
                        );
                  final range = switch (bins) {
                    HexbinLayer() => bins.countRange,
                    Histogram2DLayer() => bins.countRange,
                    _ => (min: 0.0, max: 1.0),
                  };
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ColorBar.blend(
                        range: range,
                        colorScale: ColorScale.magma,
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: Chart(
                          transition: transition,
                          coord: Cartesian(
                            x: LinearScale.auto(),
                            y: LinearScale.auto(),
                          ),
                          axes: const [
                            CartesianAxis.bottom(),
                            CartesianAxis.left(),
                          ],
                          interactive: true,
                          tooltipBuilder: _tooltip,
                          layers: [bins],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
