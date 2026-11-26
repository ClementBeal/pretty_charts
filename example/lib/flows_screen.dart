import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts.dart';

/// Where things go, and what they are made of:
/// - a Sankey diagram of the energy of a made-up country, from its sources
///   to its uses; click or tap a node to bring its flows forward;
/// - the population of the world by continent and country as a sunburst,
///   which unrolls into an icicle chart;
/// - "Ten years later": the flows and the rings move to new values;
/// - hover a node, a flow or a segment for its value.
class FlowsScreen extends StatefulWidget {
  const FlowsScreen({super.key});

  @override
  State<FlowsScreen> createState() => _FlowsScreenState();
}

typedef _Flow = ({String from, String to, double terawattHours});

class _Place {
  const _Place(this.name, {this.population = 0, this.children = const []});

  final String name;

  /// In millions; for a continent, the sum of its countries.
  final double population;

  final List<_Place> children;

  _Place grown(double factor) => _Place(
    name,
    population: population * factor,
    children: [for (final child in children) child.grown(factor)],
  );
}

class _FlowsScreenState extends State<FlowsScreen> {
  var _later = false;
  var _icicle = false;

  /// The node brought forward, or null.
  String? _focused;

  static const _energyColors = {
    'Nuclear': Color(0xFF9467BD),
    'Gas': Color(0xFF8C564B),
    'Wind': Color(0xFF17BECF),
    'Solar': Color(0xFFBCBD22),
    'Oil': Color(0xFF7F7F7F),
    'Electricity': Color(0xFF1F77B4),
    'Losses': Color(0xFFD62728),
    'Homes': Color(0xFFFF7F0E),
    'Industry': Color(0xFF2CA02C),
    'Transport': Color(0xFFE377C2),
  };

  /// Made-up flows, now and ten years later.
  static const _energy = [
    ('Nuclear', 'Electricity', 120.0, 90.0),
    ('Gas', 'Electricity', 60.0, 30.0),
    ('Wind', 'Electricity', 40.0, 110.0),
    ('Solar', 'Electricity', 15.0, 70.0),
    ('Gas', 'Homes', 50.0, 25.0),
    ('Oil', 'Transport', 140.0, 80.0),
    ('Electricity', 'Losses', 70.0, 60.0),
    ('Electricity', 'Homes', 80.0, 110.0),
    ('Electricity', 'Industry', 70.0, 90.0),
    ('Electricity', 'Transport', 15.0, 40.0),
  ];

  List<_Flow> get _flows => [
    for (final (from, to, now, later) in _energy)
      (from: from, to: to, terawattHours: _later ? later : now),
  ];

  static const _continentColors = {
    'Asia': Color(0xFFE15759),
    'Africa': Color(0xFFF28E2B),
    'Europe': Color(0xFF4E79A7),
    'Americas': Color(0xFF59A14F),
  };

  /// In millions, rounded.
  static const _world = [
    _Place(
      'Asia',
      children: [
        _Place('India', population: 1430),
        _Place('China', population: 1410),
        _Place('Indonesia', population: 280),
        _Place('Pakistan', population: 240),
        _Place('Others', population: 1390),
      ],
    ),
    _Place(
      'Africa',
      children: [
        _Place('Nigeria', population: 225),
        _Place('Ethiopia', population: 125),
        _Place('Egypt', population: 110),
        _Place('Others', population: 1000),
      ],
    ),
    _Place(
      'Europe',
      children: [
        _Place('Russia', population: 145),
        _Place('Germany', population: 84),
        _Place('France', population: 68),
        _Place('Others', population: 450),
      ],
    ),
    _Place(
      'Americas',
      children: [
        _Place('USA', population: 335),
        _Place('Brazil', population: 215),
        _Place('Mexico', population: 128),
        _Place('Others', population: 360),
      ],
    ),
  ];

  /// Ten years later, made-up: Africa grows the most, Europe shrinks.
  static const _growth = {
    'Asia': 1.05,
    'Africa': 1.25,
    'Europe': 0.98,
    'Americas': 1.06,
  };

  List<_Place> get _places => [
    for (final continent in _world)
      _later ? continent.grown(_growth[continent.name]!) : continent,
  ];

  static Widget _tooltip(BuildContext context, ChartHit hit) =>
      Text(switch (hit.item) {
        final _Flow flow =>
          '${flow.from} → ${flow.to}: ${flow.terawattHours.round()} TWh',
        final _Place place =>
          '${place.name}: ${place.population.round()} million',
        final String node => node,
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

  @override
  Widget build(BuildContext context) {
    const transition = ChartTransition(duration: Duration(milliseconds: 800));
    final sunburst = SunburstLayer.from(
      _places,
      key: 'world',
      value: (place) => place.population,
      name: (place) => place.name,
      color: (continent) => _continentColors[continent.name]!,
      children: (place) => place.children,
      hole: _icicle ? 0 : 0.25,
      label: (name, value, share) => name == 'Others' ? '' : name,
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
                onPressed: () => setState(() => _later = !_later),
                icon: Icon(_later ? Icons.undo : Icons.fast_forward),
                label: Text(_later ? 'Back to now' : 'Ten years later'),
              ),
              FilterChip(
                label: const Text('Icicle'),
                selected: _icicle,
                onSelected: (value) => setState(() => _icicle = value),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: _panel(
                    'Energy, from its sources to its uses (made-up)',
                    Chart(
                      coord: const Cartesian(
                        x: LinearScale(0, 1),
                        y: LinearScale(0, 1),
                      ),
                      transition: transition,
                      tooltipBuilder: _tooltip,
                      onSelected: (hit) {
                        if (hit?.item case final String node) {
                          setState(
                            () => _focused = _focused == node ? null : node,
                          );
                        }
                      },
                      layers: [
                        SankeyLayer.from(
                          _flows,
                          key: 'energy',
                          from: (flow) => flow.from,
                          to: (flow) => flow.to,
                          value: (flow) => flow.terawattHours,
                          color: (node) => _energyColors[node]!,
                          focused: _focused,
                          label: (name, value) => '$name ${value.round()}',
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  flex: 2,
                  child: _panel(
                    'Population of the world, in millions',
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ChartLegend(layers: [sunburst]),
                        const SizedBox(height: 8),
                        Expanded(
                          child: Chart(
                            coord: _icicle
                                ? const Cartesian(
                                    x: LinearScale(0, 1),
                                    y: LinearScale(0, 1),
                                  )
                                : const Polar(
                                    angle: LinearScale(0, 1),
                                    radius: LinearScale(0, 1),
                                  ),
                            transition: transition,
                            tooltipBuilder: _tooltip,
                            layers: [sunburst],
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
