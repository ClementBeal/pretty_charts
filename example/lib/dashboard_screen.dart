import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts.dart';

/// The charts of a dashboard, on the made-up numbers of an online shop:
/// - gauges: the load of its server, the speed of its pages with a needle
///   and colored zones, and how far the month is towards its goal;
/// - the funnel of its visitors, from a visit to a purchase;
/// - its orders of each day of the year, as a calendar;
/// - "Refresh": the gauges turn, the funnel and the days move to new values;
/// - hover a stage or a day for its value.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _random = math.Random(5);
  late var _numbers = _newNumbers();

  ({
    double load,
    double speed,
    double goal,
    List<double> funnel,
    List<double> orders,
  })
  _newNumbers() {
    final visits = 8000 + _random.nextDouble() * 4000;
    var stage = visits;
    return (
      load: 20 + _random.nextDouble() * 75,
      speed: 0.5 + _random.nextDouble() * 3,
      goal: 30 + _random.nextDouble() * 70,
      funnel: [
        for (final share in [1.0, 0.45, 0.4, 0.5, 0.7])
          stage *= share - 0.05 + _random.nextDouble() * 0.1,
      ],
      orders: [
        for (var day = 0; day < 365; day++)
          // More on weekends and before Christmas; none on some days.
          _random.nextDouble() < 0.1
              ? 0
              : (_random.nextDouble() * 10 +
                        (DateTime(2026, 1, 1 + day).weekday >= 6 ? 8 : 0) +
                        (day > 320 ? 15 : 0))
                    .roundToDouble(),
      ],
    );
  }

  static const _stages = ['Visits', 'Products', 'Carts', 'Checkouts', 'Orders'];

  Widget _tooltip(BuildContext context, ChartHit hit) =>
      Text(switch (hit.item) {
        (date: final DateTime date, value: final double? value) =>
          '${date.day}/${date.month}: ${value?.round() ?? 'no'} orders',
        final double value => value.toStringAsFixed(1),
        _ when hit.layerKey == 'funnel' =>
          '${_stages[hit.index]}: ${_numbers.funnel[hit.index].round()}',
        _ => '',
      });

  Widget _panel(String title, Widget chart) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      Expanded(child: chart),
    ],
  );

  Widget _gauge(String title, GaugeLayer gauge) => Expanded(
    child: _panel(
      title,
      Chart(
        coord: const Polar(angle: LinearScale(0, 1), radius: LinearScale(0, 1)),
        transition: const ChartTransition(
          duration: Duration(milliseconds: 900),
        ),
        tooltipBuilder: _tooltip,
        layers: [gauge],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final numbers = _numbers;
    const transition = ChartTransition(duration: Duration(milliseconds: 700));
    final funnel = FunnelLayer(
      key: 'funnel',
      values: numbers.funnel,
      names: _stages,
      colors: const [
        Color(0xFF3B528B),
        Color(0xFF2C728E),
        Color(0xFF21918C),
        Color(0xFF28AE80),
        Color(0xFF5EC962),
      ],
    );
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FilledButton.icon(
            onPressed: () => setState(() => _numbers = _newNumbers()),
            icon: const Icon(Icons.refresh),
            label: const Text('Refresh'),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              children: [
                _gauge(
                  'Server load (%)',
                  GaugeLayer(
                    key: 'load',
                    value: numbers.load,
                    color: const Color(0xFF21918C),
                    label: (value) => '${value.round()}',
                  ),
                ),
                const SizedBox(width: 24),
                _gauge(
                  'Page load (s)',
                  GaugeLayer(
                    key: 'speed',
                    value: numbers.speed,
                    max: 4,
                    color: const Color(0xFF424242),
                    needle: true,
                    bands: const [
                      (from: 0, to: 1.5, color: Color(0xFF5EC962)),
                      (from: 1.5, to: 3, color: Color(0xFFFDE725)),
                      (from: 3, to: 4, color: Color(0xFFE15759)),
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                _gauge(
                  'Monthly goal (%)',
                  GaugeLayer(
                    key: 'goal',
                    value: numbers.goal,
                    color: const Color(0xFF3B528B),
                    sweep: 0.5,
                    thickness: 0.3,
                    label: (value) => '${value.round()} %',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Expanded(
            flex: 2,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _panel(
                    'From a visit to an order, this week',
                    Chart(
                      coord: Cartesian(
                        x: LinearScale.auto(),
                        y: CategoryScale(funnel.categories),
                      ),
                      axes: const [CartesianAxis.left()],
                      transition: transition,
                      tooltipBuilder: _tooltip,
                      layers: [funnel],
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  flex: 2,
                  child: _panel(
                    'Orders of each day of 2026',
                    Align(
                      alignment: Alignment.topCenter,
                      child: AspectRatio(
                        // 53 weeks for 7 days, and the room of the axes: about square
                        // days.
                        aspectRatio: 6,
                        child: Chart(
                          coord: Cartesian(
                            x: TimeScale.auto(),
                            y: CategoryScale(CalendarHeatmapLayer.weekdays),
                          ),
                          axes: const [
                            CartesianAxis.bottom(),
                            CartesianAxis.left(),
                          ],
                          transition: transition,
                          tooltipBuilder: _tooltip,
                          layers: [
                            CalendarHeatmapLayer(
                              key: 'orders',
                              dates: [
                                for (var day = 0; day < 365; day++)
                                  DateTime(2026, 1, 1 + day),
                              ],
                              values: [
                                for (final orders in numbers.orders)
                                  orders == 0 ? double.nan : orders,
                              ],
                              start: DateTime(2026, 1, 1),
                              end: DateTime(2026, 12, 31),
                            ),
                          ],
                        ),
                      ),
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
