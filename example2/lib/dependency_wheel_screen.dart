import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

/// The messages the teams of a company send each other, as a dependency
/// wheel: each team an arc, each pair of teams a ribbon.
///
/// - "Next month": the arcs and the ribbons grow and shrink;
/// - click or tap a team to bring its messages forward, again to let go;
/// - hover a team or a ribbon for its messages;
/// - drag to turn the wheel, scroll or pinch to zoom.
class DependencyWheelScreen extends StatefulWidget {
  const DependencyWheelScreen({super.key});

  @override
  State<DependencyWheelScreen> createState() => _DependencyWheelScreenState();
}

typedef _Flow = ({String from, String to, double messages});

class _DependencyWheelScreenState extends State<DependencyWheelScreen> {
  var _month = 0;

  /// The team brought forward, or null.
  String? _focused;

  static const _months = ['January', 'February', 'March'];

  static const _colors = {
    'Engineering': Color(0xFF8DA0CB),
    'Product': Color(0xFF66C2A5),
    'Design': Color(0xFFE78AC3),
    'Sales': Color(0xFFFC8D62),
    'Support': Color(0xFFFFD92F),
    'Marketing': Color(0xFFA6D854),
  };

  /// Made-up numbers of messages, one per month.
  static const _messages = [
    ('Engineering', 'Product', [320.0, 280.0, 410.0]),
    ('Product', 'Design', [210.0, 260.0, 190.0]),
    ('Design', 'Engineering', [150.0, 120.0, 220.0]),
    ('Sales', 'Support', [90.0, 160.0, 120.0]),
    ('Support', 'Engineering', [180.0, 250.0, 140.0]),
    ('Marketing', 'Sales', [140.0, 110.0, 230.0]),
    ('Marketing', 'Design', [60.0, 90.0, 150.0]),
    ('Product', 'Sales', [70.0, 60.0, 110.0]),
    ('Support', 'Product', [80.0, 130.0, 60.0]),
    ('Engineering', 'Engineering', [120.0, 100.0, 140.0]),
  ];

  List<_Flow> get _flows => [
    for (final (from, to, counts) in _messages)
      (from: from, to: to, messages: counts[_month]),
  ];

  static Widget _tooltip(BuildContext context, ChartHit hit) =>
      switch (hit.item) {
        final _Flow flow => Text(
          '${flow.from} → ${flow.to}: ${flow.messages.round()} messages',
        ),
        final String team => Text(team),
        _ => const SizedBox.shrink(),
      };

  @override
  Widget build(BuildContext context) {
    final layers = [
      DependencyWheelLayer.from(
        _flows,
        key: 'messages',
        from: (flow) => flow.from,
        to: (flow) => flow.to,
        value: (flow) => flow.messages,
        color: (team) => _colors[team]!,
        focused: _focused,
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
                onPressed: () =>
                    setState(() => _month = (_month + 1) % _months.length),
                icon: const Icon(Icons.skip_next),
                label: const Text('Next month'),
              ),
              Text(
                'Messages between teams in ${_months[_month]} (made-up data)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: 12),
          ChartLegend(layers: layers),
          const SizedBox(height: 8),
          Expanded(
            child: Chart(
              coord: const Polar(
                angle: LinearScale(0, 1),
                // Room for the names of the teams.
                radius: LinearScale(0, 1.3),
              ),
              transition: const ChartTransition(
                duration: Duration(milliseconds: 800),
              ),
              interactive: true,
              tooltipBuilder: _tooltip,
              onSelected: (hit) {
                if (hit?.item case final String team) {
                  setState(() => _focused = _focused == team ? null : team);
                }
              },
              layers: layers,
            ),
          ),
        ],
      ),
    );
  }
}
