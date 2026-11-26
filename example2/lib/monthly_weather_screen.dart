import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

/// Made-up weather of two cities over a year, to show cyclic data: in polar,
/// the year ends where it starts.
///
/// - "Cartesian" / "Polar": the chart rolls up into a circle or unrolls, axes
///   included: the x axis curls into the circle and its ticks into spokes as
///   they fade into the grid of the other. Temperature lines close into rings,
///   rainfall bars become a rose chart;
/// - "Temperatures" / "Rainfall": each line breaks into pieces that swell
///   into the bars of its city, and the measures slide into the bars;
/// - "New data": the measures move;
/// - hover or tap a point or a bar for its value;
/// - in polar, drag to turn the year around, scroll or pinch to zoom along
///   the radius, double-tap to go back.
class MonthlyWeatherScreen extends StatefulWidget {
  const MonthlyWeatherScreen({super.key});

  @override
  State<MonthlyWeatherScreen> createState() => _MonthlyWeatherScreenState();
}

/// A city whose weather follows a cosine over the year. Months go from 0 (the
/// start of January) to 12 (the end of December).
typedef _City = ({
  String name,
  Color color,
  ({double mean, double swing, double coldestMonth}) temperature,
  ({double mean, double swing, double wettestMonth}) rainfall,
});

enum _Weather { temperatures, rainfall }

class _MonthlyWeatherScreenState extends State<MonthlyWeatherScreen> {
  static const List<_City> _cities = [
    (
      name: 'Northern city',
      color: Colors.blue,
      temperature: (mean: 12, swing: 8, coldestMonth: 0.5),
      rainfall: (mean: 60, swing: 30, wettestMonth: 10.5),
    ),
    (
      name: 'Southern city',
      color: Colors.orange,
      temperature: (mean: 18, swing: 5, coldestMonth: 6.5),
      rainfall: (mean: 45, swing: 35, wettestMonth: 5.5),
    ),
  ];

  static const _monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  /// 12 is the start of the next January.
  static String _monthName(double month) => _monthNames[month.round() % 12];

  /// One point a week, up to the start of the next January to close the
  /// year: enough for the line to look smooth.
  static final _lineMonths = [for (var week = 0; week <= 48; week++) week / 4];

  /// A temperature measure every week or so: 4 per month.
  static final _measureMonths = [for (var i = 0; i < 48; i++) i / 4];

  static final _months = [for (var month = 0; month < 12; month++) month];

  final _random = Random();
  var _polar = true;
  var _weather = _Weather.temperatures;
  late var _measures = _takeMeasures();

  /// A cosine over the year, lowest at [lowestMonth].
  static double _seasonal(
    double mean,
    double swing,
    double lowestMonth,
    double month,
  ) => mean - swing * cos(2 * pi * (month - lowestMonth) / 12);

  static double _temperature(_City city, double month) => _seasonal(
    city.temperature.mean,
    city.temperature.swing,
    city.temperature.coldestMonth,
    month,
  );

  // The wettest month is half a year after the driest one.
  static double _rainfall(_City city, double month) => _seasonal(
    city.rainfall.mean,
    city.rainfall.swing,
    city.rainfall.wettestMonth - 6,
    month,
  );

  /// For each city, temperatures ±2° and monthly rainfalls ±15 mm.
  ({List<List<double>> temperatures, List<List<double>> rainfalls})
  _takeMeasures() => (
    temperatures: [
      for (final city in _cities)
        [
          for (final month in _measureMonths)
            _temperature(city, month) + (_random.nextDouble() - 0.5) * 4,
        ],
    ],
    rainfalls: [
      for (final city in _cities)
        [
          // The rainfall of a month is measured in its middle.
          for (final month in _months)
            max(
              0,
              _rainfall(city, month + 0.5) + (_random.nextDouble() - 0.5) * 30,
            ),
        ],
    ],
  );

  List<ChartLayer> get _temperatureLayers => [
    for (final (index, city) in _cities.indexed) ...[
      ScatterLayer(
        key: '${city.name} temperature measures',
        x: _measureMonths,
        y: _measures.temperatures[index],
        color: city.color.withValues(alpha: 0.4),
        radius: 3,
      ),
      LineLayer(
        key: '${city.name} temperature trend',
        label: city.name,
        x: _lineMonths,
        y: [for (final month in _lineMonths) _temperature(city, month)],
        color: city.color,
        strokeWidth: 3,
      ),
    ],
  ];

  /// Each month holds the bars of both cities side by side.
  List<ChartLayer> get _rainfallLayers {
    const barWidth = 0.4;
    return [
      for (final (index, city) in _cities.indexed)
        BarLayer(
          key: '${city.name} rainfall',
          label: city.name,
          // 0.1 of margin at the start of the month, then the bars in order.
          x: [
            for (final month in _months)
              month + 0.1 + barWidth / 2 + index * barWidth,
          ],
          y: _measures.rainfalls[index],
          color: city.color,
          width: barWidth,
        ),
    ];
  }

  Widget _tooltip(BuildContext context, ChartHit hit) {
    final city = _cities.firstWhere(
      (city) => (hit.layerKey as String).startsWith(city.name),
    );
    final month = _monthNames[hit.x.floor() % 12];
    final value = switch (_weather) {
      _Weather.temperatures => '${hit.y.toStringAsFixed(1)} °C',
      _Weather.rainfall => '${hit.y.round()} mm',
    };
    return Text('${city.name}, $month: $value');
  }

  @override
  Widget build(BuildContext context) {
    final layers = switch (_weather) {
      _Weather.temperatures => _temperatureLayers,
      _Weather.rainfall => _rainfallLayers,
    };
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
                onPressed: () => setState(() => _polar = !_polar),
                icon: Icon(_polar ? Icons.show_chart : Icons.radar),
                label: Text(_polar ? 'Cartesian' : 'Polar'),
              ),
              SegmentedButton<_Weather>(
                segments: const [
                  ButtonSegment(
                    value: _Weather.temperatures,
                    icon: Icon(Icons.thermostat),
                    label: Text('Temperatures'),
                  ),
                  ButtonSegment(
                    value: _Weather.rainfall,
                    icon: Icon(Icons.water_drop),
                    label: Text('Rainfall'),
                  ),
                ],
                selected: {_weather},
                onSelectionChanged: (selection) =>
                    setState(() => _weather = selection.single),
              ),
              FilledButton.tonalIcon(
                onPressed: () => setState(() => _measures = _takeMeasures()),
                icon: const Icon(Icons.refresh),
                label: const Text('New data'),
              ),
              Text(switch (_weather) {
                _Weather.temperatures => 'Temperatures, °C (made-up data)',
                _Weather.rainfall => 'Monthly rainfall, mm (made-up data)',
              }),
            ],
          ),
          const SizedBox(height: 12),
          ChartLegend(layers: layers),
          const SizedBox(height: 8),
          Expanded(
            child: Chart(
              coord: _polar
                  ? Polar(
                      angle: const LinearScale(0, 12),
                      radius: LinearScale.auto(includeZero: true),
                    )
                  : Cartesian(
                      x: const LinearScale(0, 12),
                      y: LinearScale.auto(includeZero: true),
                    ),
              axes: const [
                CartesianAxis.bottom(tickCount: 12, formatLabel: _monthName),
                CartesianAxis.left(),
                PolarAxis(formatAngleLabel: _monthName),
              ],
              transition: const ChartTransition(
                duration: Duration(milliseconds: 1000),
              ),
              interactive: true,
              tooltipBuilder: _tooltip,
              layers: layers,
            ),
          ),
        ],
      ),
    );
  }
}
