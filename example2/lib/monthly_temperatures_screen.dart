import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

/// Made-up temperatures of two cities over a year, to show cyclic data: in
/// polar, the year ends where it starts and each line closes into a ring.
///
/// - "Cartesian" / "Polar": the chart morphs into the other coordinate system,
///   and the axes of one fade into the grid of the other;
/// - "New data": the measures move.
class MonthlyTemperaturesScreen extends StatefulWidget {
  const MonthlyTemperaturesScreen({super.key});

  @override
  State<MonthlyTemperaturesScreen> createState() =>
      _MonthlyTemperaturesScreenState();
}

/// A city whose temperature follows a cosine over the year, coldest in
/// [coldestMonth] (0 is the start of January).
typedef _City = ({
  String name,
  Color color,
  double meanTemperature,
  double seasonalSwing,
  double coldestMonth,
});

class _MonthlyTemperaturesScreenState extends State<MonthlyTemperaturesScreen> {
  static const List<_City> _cities = [
    (
      name: 'Northern city',
      color: Colors.blue,
      meanTemperature: 12,
      seasonalSwing: 8,
      coldestMonth: 0.5,
    ),
    (
      name: 'Southern city',
      color: Colors.orange,
      meanTemperature: 18,
      seasonalSwing: 5,
      coldestMonth: 6.5,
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

  /// A measure every week or so: 4 per month.
  static final _measureMonths = [for (var i = 0; i < 48; i++) i / 4];

  final _random = Random();
  var _polar = true;
  late List<List<double>> _measures = _takeMeasures();

  static double _temperature(_City city, double month) =>
      city.meanTemperature -
      city.seasonalSwing * cos(2 * pi * (month - city.coldestMonth) / 12);

  /// For each city, the temperature of each measure month, ±2°.
  List<List<double>> _takeMeasures() => [
    for (final city in _cities)
      [
        for (final month in _measureMonths)
          _temperature(city, month) + (_random.nextDouble() - 0.5) * 4,
      ],
  ];

  @override
  Widget build(BuildContext context) {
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
              FilledButton.tonalIcon(
                onPressed: () => setState(() => _measures = _takeMeasures()),
                icon: const Icon(Icons.refresh),
                label: const Text('New data'),
              ),
              for (final city in _cities)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 12, color: city.color),
                    const SizedBox(width: 4),
                    Text(city.name),
                  ],
                ),
              const Text('Monthly temperatures, °C (made-up data)'),
            ],
          ),
          const SizedBox(height: 16),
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
              layers: [
                for (final (index, city) in _cities.indexed) ...[
                  ScatterLayer(
                    key: '${city.name} measures',
                    x: _measureMonths,
                    y: _measures[index],
                    color: city.color.withValues(alpha: 0.4),
                    radius: 3,
                  ),
                  LineLayer(
                    key: '${city.name} trend',
                    x: _lineMonths,
                    y: [
                      for (final month in _lineMonths)
                        _temperature(city, month),
                    ],
                    color: city.color,
                    strokeWidth: 3,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
