import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

/// Made-up countries of three regions, each a bubble: its income along x, its
/// life expectancy along y, its population as its area.
///
/// - "Next decade": the countries get richer, live longer and grow, each
///   bubble moving and swelling;
/// - "Linear" / "Log": the x axis switches scale; incomes differ by a factor
///   more than by an amount, so a log scale spreads them out;
/// - hover or tap a bubble for its country.
class BubbleScreen extends StatefulWidget {
  const BubbleScreen({super.key});

  @override
  State<BubbleScreen> createState() => _BubbleScreenState();
}

typedef _Country = ({
  String name,
  double income,
  double lifeExpectancy,
  double population,
});

typedef _Region = ({String name, Color color, List<_Country> countries});

class _BubbleScreenState extends State<BubbleScreen> {
  static const _firstYear = 1980;
  static const _lastYear = 2020;

  var _year = _firstYear;
  var _logScale = true;

  /// The same countries every time: the decades move them, not chance.
  static final List<_Region> _regionsIn1980 = () {
    final random = Random(7);
    _Country country(String name, double income, double life) => (
      name: name,
      income: income * pow(2, random.nextDouble() * 2 - 1),
      lifeExpectancy: life + random.nextDouble() * 10 - 5,
      // From 1 to 200 million people, as many in each tenfold.
      population: 1e6 * pow(200, random.nextDouble()),
    );
    return [
      (
        name: 'Northland',
        color: Colors.indigo,
        countries: [
          for (var i = 1; i <= 8; i++) country('Northland $i', 20000, 74),
        ],
      ),
      (
        name: 'Midland',
        color: Colors.teal,
        countries: [
          for (var i = 1; i <= 10; i++) country('Midland $i', 5000, 64),
        ],
      ),
      (
        name: 'Southland',
        color: Colors.orange,
        countries: [
          for (var i = 1; i <= 12; i++) country('Southland $i', 1200, 52),
        ],
      ),
    ];
  }();

  /// [country] [years] after 1980: the poorer, the faster it catches up.
  static _Country _after(_Country country, int years) {
    final catchUp = 0.01 + 0.02 * (1 - log(country.income) / log(60000));
    return (
      name: country.name,
      income: country.income * pow(1 + catchUp, years),
      lifeExpectancy: min(
        84,
        country.lifeExpectancy + years * (85 - country.lifeExpectancy) / 120,
      ),
      population: country.population * pow(1.012, years),
    );
  }

  /// The largest population, in 2020: every bubble, every year, is sized
  /// against it, so that bubbles compare across regions and years.
  static final double _maxPopulation = [
    for (final region in _regionsIn1980)
      for (final country in region.countries)
        _after(country, _lastYear - _firstYear).population,
  ].reduce(max);

  List<ChartLayer> get _layers => [
    for (final region in _regionsIn1980)
      BubbleLayer.from(
        [
          for (final country in region.countries)
            _after(country, _year - _firstYear),
        ],
        key: region.name,
        label: region.name,
        x: (country) => country.income,
        y: (country) => country.lifeExpectancy,
        size: (country) => country.population,
        maxSize: _maxPopulation,
        maxRadius: 36,
        color: region.color.withValues(alpha: 0.6),
      ),
  ];

  static Widget _tooltip(BuildContext context, ChartHit hit) {
    final country = hit.item! as _Country;
    return Text(
      '${country.name}\n'
      'Income: \$${country.income.round()} per person\n'
      'Life expectancy: ${country.lifeExpectancy.toStringAsFixed(1)} years\n'
      'Population: ${(country.population / 1e6).toStringAsFixed(1)} million',
    );
  }

  @override
  Widget build(BuildContext context) {
    final layers = _layers;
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
                onPressed: () => setState(
                  () => _year = _year == _lastYear ? _firstYear : _year + 10,
                ),
                icon: const Icon(Icons.skip_next),
                label: Text(
                  _year == _lastYear ? 'Back to 1980' : 'Next decade',
                ),
              ),
              FilledButton.tonalIcon(
                onPressed: () => setState(() => _logScale = !_logScale),
                icon: const Icon(Icons.swap_horiz),
                label: Text(_logScale ? 'Linear' : 'Log'),
              ),
              Text('$_year', style: Theme.of(context).textTheme.titleLarge),
              const Text('Hover or tap a bubble (made-up data).'),
            ],
          ),
          const SizedBox(height: 12),
          ChartLegend(layers: layers),
          const SizedBox(height: 8),
          Expanded(
            child: Chart(
              coord: Cartesian(
                x: _logScale ? LogScale.auto() : LinearScale.auto(),
                y: LinearScale.auto(),
              ),
              axes: const [
                CartesianAxis.bottom(
                  title: 'Income per person (\$)',
                  grid: true,
                ),
                CartesianAxis.left(
                  title: 'Life expectancy (years)',
                  grid: true,
                ),
              ],
              transition: const ChartTransition(
                duration: Duration(milliseconds: 1000),
              ),
              tooltipBuilder: _tooltip,
              layers: layers,
            ),
          ),
        ],
      ),
    );
  }
}
