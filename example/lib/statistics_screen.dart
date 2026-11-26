import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts.dart';

/// The usual charts of statistics, on the same made-up survey of heights:
/// - a histogram of the heights, in about 5, 10, 20 or 40 bins: the bars
///   split and merge;
/// - box plots of the heights in four countries, with their outliers;
/// - the mean height by age, with error bars of one standard deviation;
/// - the share of each activity of the day, as stacked areas, in hours or
///   in percents;
/// - "New survey": every chart moves to new data;
/// - hover a bar, a box or an area for its values.
class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({super.key});

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  static const _countries = ['Netherlands', 'France', 'Japan', 'Peru'];
  static const _meanHeights = [182.0, 175.0, 171.0, 165.0];
  static const _ages = <double>[4, 6, 8, 10, 12, 14, 16, 18];

  static const _blue = Color(0xFF1F77B4);
  static const _orange = Color(0xFFFF7F0E);

  final _random = math.Random(4);
  var _binCount = 20;
  var _normalized = false;
  late var _survey = _newSurvey();

  /// A number around 0, most often between -1 and 1.
  double _gaussian() =>
      math.sqrt(-2 * math.log(1 - _random.nextDouble())) *
      math.cos(2 * math.pi * _random.nextDouble());

  ({
    List<List<double>> heights,
    List<double> meansByAge,
    List<double> deviationsByAge,
    List<List<double>> hours,
  })
  _newSurvey() => (
    heights: [
      for (final mean in _meanHeights)
        [
          for (var i = 0; i < 150; i++) mean + 7 * _gaussian(),
          // A few unusually tall or short people.
          for (var i = 0; i < 3; i++) mean + 30 * _gaussian(),
        ],
    ],
    meansByAge: [for (final age in _ages) 85 + 6.5 * age + 2 * _gaussian()],
    deviationsByAge: [
      for (final age in _ages) 3 + age * 0.4 + _random.nextDouble(),
    ],
    hours: [
      for (final base in [8.0, 7.0, 3.0, 2.0])
        [
          for (var month = 0; month < 12; month++)
            math.max(0.5, base + 1.2 * _gaussian()),
        ],
    ],
  );

  static Widget _tooltip(BuildContext context, ChartHit hit) =>
      Text(switch (hit.item) {
        (min: final double min, max: final double max, count: final int n) =>
          '$n people from ${min.round()} to ${max.round()} cm',
        final BoxStats box =>
          'Median ${box.median.toStringAsFixed(1)} cm\n'
              'Quartiles ${box.q1.toStringAsFixed(1)} to '
              '${box.q3.toStringAsFixed(1)}\n'
              '${box.outliers.length} outliers',
        final String activity => activity,
        _ => '${hit.x.toStringAsFixed(1)}: ${hit.y.toStringAsFixed(1)}',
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
    final survey = _survey;
    final countries = CategoryScale(_countries);
    const transition = ChartTransition(duration: Duration(milliseconds: 700));
    const activities = [
      ('Sleep', Color(0xFF3B528B)),
      ('Work', Color(0xFF21918C)),
      ('Leisure', Color(0xFF5EC962)),
      ('Commute', Color(0xFFFDE725)),
    ];
    final stacked = StackedAreaLayer(
      key: 'day',
      x: [for (var month = 0; month < 12; month++) month.toDouble()],
      series: [
        for (final (i, (label, color)) in activities.indexed)
          (label: label, color: color, y: survey.hours[i]),
      ],
      normalized: _normalized,
    );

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
                onPressed: () => setState(() => _survey = _newSurvey()),
                icon: const Icon(Icons.shuffle),
                label: const Text('New survey'),
              ),
              SegmentedButton<int>(
                segments: [
                  for (final count in const [5, 10, 20, 40])
                    ButtonSegment(value: count, label: Text('~$count bins')),
                ],
                selected: {_binCount},
                showSelectedIcon: false,
                onSelectionChanged: (selected) =>
                    setState(() => _binCount = selected.single),
              ),
              FilterChip(
                label: const Text('Areas in percents'),
                selected: _normalized,
                onSelected: (value) => setState(() => _normalized = value),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: _panel(
                    'Heights of everyone',
                    Chart(
                      transition: transition,
                      // The bars stand on the x axis.
                      coord: Cartesian(
                        x: LinearScale.auto(),
                        y: LinearScale.auto(includeZero: true),
                      ),
                      axes: const [
                        CartesianAxis.bottom(title: 'Height (cm)'),
                        CartesianAxis.left(title: 'People', grid: true),
                      ],
                      tooltipBuilder: _tooltip,
                      layers: [
                        HistogramLayer(
                          key: 'heights',
                          values: survey.heights.expand((h) => h).toList(),
                          color: _blue,
                          binCount: _binCount,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: _panel(
                    'Heights by country',
                    Chart(
                      transition: transition,
                      coord: Cartesian(x: countries, y: LinearScale.auto()),
                      axes: const [
                        CartesianAxis.bottom(),
                        CartesianAxis.left(title: 'Height (cm)', grid: true),
                      ],
                      tooltipBuilder: _tooltip,
                      layers: [
                        BoxPlotLayer(
                          key: 'countries',
                          x: [
                            for (final country in _countries)
                              countries.valueOf(country),
                          ],
                          samples: survey.heights,
                          color: _orange,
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
            child: Row(
              children: [
                Expanded(
                  child: _panel(
                    'Mean height by age, ± one standard deviation',
                    Chart(
                      transition: transition,
                      coord: Cartesian(
                        x: LinearScale.auto(),
                        y: LinearScale.auto(),
                      ),
                      axes: const [
                        CartesianAxis.bottom(title: 'Age'),
                        CartesianAxis.left(title: 'Height (cm)', grid: true),
                      ],
                      tooltipBuilder: _tooltip,
                      layers: [
                        AreaLayer(
                          key: 'trend',
                          x: _ages,
                          y: survey.meansByAge,
                          baseline: 80,
                          color: const Color(0x221F77B4),
                          lineColor: _blue,
                        ),
                        ErrorBarLayer(
                          key: 'deviations',
                          x: _ages,
                          y: survey.meansByAge,
                          error: survey.deviationsByAge,
                          color: _blue,
                        ),
                        ScatterLayer(
                          key: 'means',
                          x: _ages,
                          y: survey.meansByAge,
                          color: _blue,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: _panel(
                    'A day, month by month',
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ChartLegend(layers: [stacked]),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Chart(
                            transition: transition,
                            coord: Cartesian(
                              x: const LinearScale(0, 11),
                              y: LinearScale.auto(includeZero: true),
                            ),
                            axes: [
                              const CartesianAxis.bottom(title: 'Month'),
                              CartesianAxis.left(
                                title: _normalized ? '%' : 'Hours',
                                grid: true,
                              ),
                            ],
                            tooltipBuilder: _tooltip,
                            layers: [stacked],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
