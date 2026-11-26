import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

/// The most populous countries of each continent, as tiles of a treemap.
///
/// - "2000" / "2023": the tiles grow and shrink, each moving to its new
///   place;
/// - click or tap a tile to see only its continent, again to see them all;
/// - hover a tile for its population;
/// - scroll or pinch to zoom on the small tiles, whose names appear when
///   they fit, drag to move, double-tap to go back.
class TreemapScreen extends StatefulWidget {
  const TreemapScreen({super.key});

  @override
  State<TreemapScreen> createState() => _TreemapScreenState();
}

/// A continent, with its countries, or a country, with its population in
/// 2000 and in 2023, in millions.
class _Place {
  const _Place(
    this.name, {
    this.color = const Color(0x00000000),
    this.populations = const (0, 0),
    this.countries = const [],
  });

  final String name;
  final Color color;
  final (double, double) populations;
  final List<_Place> countries;
}

class _TreemapScreenState extends State<TreemapScreen> {
  var _recent = true;

  /// The continent shown alone, or null for all of them.
  String? _continent;

  /// Rounded, from the UN World Population Prospects.
  static const _continents = [
    _Place(
      'Asia',
      color: Color(0xFF8DA0CB),
      countries: [
        _Place('China', populations: (1264, 1410)),
        _Place('India', populations: (1057, 1438)),
        _Place('Indonesia', populations: (214, 278)),
        _Place('Pakistan', populations: (154, 240)),
        _Place('Bangladesh', populations: (129, 173)),
        _Place('Japan', populations: (127, 124)),
        _Place('Philippines', populations: (78, 117)),
        _Place('Vietnam', populations: (80, 99)),
      ],
    ),
    _Place(
      'Africa',
      color: Color(0xFFFC8D62),
      countries: [
        _Place('Nigeria', populations: (123, 224)),
        _Place('Ethiopia', populations: (67, 127)),
        _Place('Egypt', populations: (71, 113)),
        _Place('DR Congo', populations: (49, 102)),
        _Place('Tanzania', populations: (34, 67)),
        _Place('South Africa', populations: (46, 61)),
      ],
    ),
    _Place(
      'Americas',
      color: Color(0xFF66C2A5),
      countries: [
        _Place('United States', populations: (282, 335)),
        _Place('Brazil', populations: (175, 216)),
        _Place('Mexico', populations: (98, 128)),
        _Place('Colombia', populations: (40, 52)),
        _Place('Argentina', populations: (37, 46)),
        _Place('Canada', populations: (31, 39)),
      ],
    ),
    _Place(
      'Europe',
      color: Color(0xFFE78AC3),
      countries: [
        _Place('Russia', populations: (147, 144)),
        _Place('Germany', populations: (82, 84)),
        _Place('United Kingdom', populations: (59, 68)),
        _Place('France', populations: (61, 68)),
        _Place('Italy', populations: (57, 59)),
        _Place('Spain', populations: (41, 48)),
      ],
    ),
    _Place(
      'Oceania',
      color: Color(0xFFFFD92F),
      countries: [
        _Place('Australia', populations: (19, 27)),
        _Place('Papua New Guinea', populations: (5.5, 10)),
        _Place('New Zealand', populations: (3.9, 5.2)),
      ],
    ),
  ];

  double _population(_Place country) =>
      _recent ? country.populations.$2 : country.populations.$1;

  /// The continent of [country].
  static _Place _continentOf(_Place country) =>
      _continents.firstWhere((c) => c.countries.contains(country));

  Widget _tooltip(BuildContext context, ChartHit hit) {
    final country = hit.item! as _Place;
    return Text(
      '${country.name} (${_continentOf(country).name}): '
      '${_population(country).round()} M',
    );
  }

  TreemapLayer<_Place> _layer(
    List<_Place> continents, {
    double aspectRatio = 1,
  }) => TreemapLayer.from(
    continents,
    key: 'population',
    value: _population,
    name: (place) => place.name,
    color: (continent) => continent.color,
    children: (place) => place.countries,
    aspectRatio: aspectRatio,
  );

  @override
  Widget build(BuildContext context) {
    final continents = [
      for (final continent in _continents)
        if (_continent == null || continent.name == _continent) continent,
    ];
    final total = continents
        .expand((continent) => continent.countries)
        .fold(0.0, (sum, country) => sum + _population(country));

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
                onPressed: () => setState(() => _recent = !_recent),
                icon: const Icon(Icons.update),
                label: Text(_recent ? '2000' : '2023'),
              ),
              Text(
                '${_continent ?? 'Most populous countries'} in '
                '${_recent ? 2023 : 2000}: ${total.round()} M',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: 12),
          // The legend does not depend on the shape of the plot.
          ChartLegend(layers: [_layer(continents)]),
          const SizedBox(height: 8),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) => Chart(
                coord: const Cartesian(
                  x: LinearScale(0, 1),
                  y: LinearScale(0, 1),
                ),
                transition: const ChartTransition(
                  duration: Duration(milliseconds: 800),
                ),
                interactive: true,
                tooltipBuilder: _tooltip,
                onSelected: (hit) {
                  if (hit?.item case final _Place country) {
                    setState(() {
                      final continent = _continentOf(country).name;
                      _continent = _continent == null ? continent : null;
                    });
                  }
                },
                layers: [
                  _layer(
                    continents,
                    // Without axes, the plot fills the chart.
                    aspectRatio: constraints.maxWidth / constraints.maxHeight,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
