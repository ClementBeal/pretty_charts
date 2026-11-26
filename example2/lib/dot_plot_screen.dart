import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

/// A dot plot: one row per school, a dot for the salary of its graduates
/// when they start, another ten years later, and a line between them.
///
/// - "Sort by": the rows slide to their new places, names and dots
///   together;
/// - hover or tap a dot for its school.
class DotPlotScreen extends StatefulWidget {
  const DotPlotScreen({super.key});

  @override
  State<DotPlotScreen> createState() => _DotPlotScreenState();
}

typedef _School = ({String name, double start, double later});

enum _Order { name, start, rise }

class _DotPlotScreenState extends State<DotPlotScreen> {
  var _order = _Order.rise;

  /// Made-up yearly salaries, in dollars.
  static const List<_School> _schools = [
    (name: 'Brown', start: 87400, later: 123000),
    (name: 'NYU', start: 93200, later: 135000),
    (name: 'Notre Dame', start: 91000, later: 131000),
    (name: 'Cornell', start: 94500, later: 138000),
    (name: 'Tufts', start: 90100, later: 129000),
    (name: 'Yale', start: 98700, later: 142000),
    (name: 'Dartmouth', start: 99800, later: 143000),
    (name: 'Chicago', start: 95500, later: 137000),
    (name: 'Columbia', start: 96500, later: 140000),
    (name: 'Duke', start: 99000, later: 145000),
    (name: 'Georgetown', start: 97200, later: 141000),
    (name: 'Princeton', start: 100000, later: 146000),
    (name: 'U.Penn', start: 98000, later: 144000),
    (name: 'Stanford', start: 105000, later: 150000),
    (name: 'MIT', start: 102000, later: 148000),
    (name: 'Harvard', start: 107000, later: 155000),
  ];

  static const _startColor = Color(0xFF26A69A);
  static const _laterColor = Color(0xFF5C6BC0);

  /// The schools from the bottom of the chart to its top: the largest at
  /// the top.
  CategoryScale get _rows {
    final schools = [..._schools]
      ..sort(
        (a, b) => switch (_order) {
          // A at the top.
          _Order.name => b.name.compareTo(a.name),
          _Order.start => a.start.compareTo(b.start),
          _Order.rise => (a.later - a.start).compareTo(b.later - b.start),
        },
      );
    return CategoryScale([for (final school in schools) school.name]);
  }

  static Widget _tooltip(BuildContext context, ChartHit hit) {
    final school = hit.item! as _School;
    return Text(
      '${school.name}\n'
      'Starting: ${_thousands(school.start)}\n'
      'Ten years later: ${_thousands(school.later)}',
    );
  }

  static String _thousands(double dollars) => '\$${(dollars / 1000).round()}k';

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    double rowOf(_School school) => rows.valueOf(school.name);
    final layers = <ChartLayer>[
      // A line between the two dots of each school, broken between schools.
      LineLayer(
        key: 'rises',
        x: [
          for (final school in _schools) ...[
            school.start,
            school.later,
            double.nan,
          ],
        ],
        y: [
          for (final school in _schools) ...[
            rowOf(school),
            rowOf(school),
            double.nan,
          ],
        ],
        color: const Color(0xFFBDBDBD),
        strokeWidth: 3,
      ),
      ScatterLayer.from(
        _schools,
        key: 'start',
        label: 'Starting salary',
        x: (school) => school.start,
        y: rowOf,
        color: _startColor,
        radius: 6,
      ),
      ScatterLayer.from(
        _schools,
        key: 'later',
        label: 'Ten years later',
        x: (school) => school.later,
        y: rowOf,
        color: _laterColor,
        radius: 6,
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
              const Text('Sort by'),
              SegmentedButton<_Order>(
                segments: const [
                  ButtonSegment(value: _Order.name, label: Text('Name')),
                  ButtonSegment(
                    value: _Order.start,
                    label: Text('Starting salary'),
                  ),
                  ButtonSegment(value: _Order.rise, label: Text('Rise')),
                ],
                selected: {_order},
                onSelectionChanged: (selection) =>
                    setState(() => _order = selection.single),
              ),
              const Text('Hover or tap a dot (made-up data).'),
            ],
          ),
          const SizedBox(height: 12),
          ChartLegend(layers: layers),
          const SizedBox(height: 8),
          Expanded(
            child: Chart(
              coord: Cartesian(x: LinearScale.auto(), y: rows),
              axes: const [
                CartesianAxis.bottom(
                  title: 'Yearly salary',
                  formatLabel: _thousands,
                  grid: true,
                ),
                CartesianAxis.left(grid: true),
              ],
              transition: const ChartTransition(
                duration: Duration(milliseconds: 800),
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
