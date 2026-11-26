import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

/// Made-up growth of two bacterial strains over a day, to show dates, a log
/// scale, axis titles, a grid, a legend and tooltips.
///
/// - "Log" / "Linear": the y axis switches scale; on a linear one, the start
///   of the growth is flat against 0;
/// - "New data": the measures move;
/// - hover or tap a point for its values; drag, pinch or scroll to zoom.
class GrowthScreen extends StatefulWidget {
  const GrowthScreen({super.key});

  @override
  State<GrowthScreen> createState() => _GrowthScreenState();
}

/// A strain following a logistic growth: exponential at first, then slowing
/// down as it reaches [maxCells] per mL.
typedef _Strain = ({
  String name,
  Color color,
  double initialCells,
  double maxCells,
  double growthPerHour,
});

/// A cell count at a time, measured or given by the model.
typedef _Measure = ({DateTime time, double cells});

class _GrowthScreenState extends State<GrowthScreen> {
  static const List<_Strain> _strains = [
    (
      name: 'Strain A',
      color: Colors.teal,
      initialCells: 1e3,
      maxCells: 1e9,
      growthPerHour: 1.2,
    ),
    (
      name: 'Strain B',
      color: Colors.purple,
      initialCells: 1e3,
      maxCells: 3e8,
      growthPerHour: 0.8,
    ),
  ];

  static final _start = DateTime(2024, 3, 1, 8);

  /// A measure every 30 minutes for 24 hours.
  static final _measureHours = [for (var i = 0; i <= 48; i++) i / 2];

  /// Every 6 minutes: enough for the model line to look smooth.
  static final _modelHours = [for (var i = 0; i <= 240; i++) i / 10];

  static DateTime _timeAt(double hours) =>
      _start.add(Duration(minutes: (hours * 60).round()));

  static double _cells(_Strain strain, double hours) =>
      strain.maxCells /
      (1 +
          (strain.maxCells / strain.initialCells - 1) *
              exp(-strain.growthPerHour * hours));

  final _random = Random();
  final _controller = ChartController();
  var _logScale = true;
  late var _measures = _takeMeasures();

  /// For each strain, measures up to 25% off the model, either way: cell
  /// counts are off by a factor rather than by an amount.
  List<List<_Measure>> _takeMeasures() => [
    for (final strain in _strains)
      [
        for (final hours in _measureHours)
          (
            time: _timeAt(hours),
            cells:
                _cells(strain, hours) * pow(1.25, _random.nextDouble() * 2 - 1),
          ),
      ],
  ];

  static List<_Measure> _model(_Strain strain) => [
    for (final hours in _modelHours)
      (time: _timeAt(hours), cells: _cells(strain, hours)),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// The layers read the measures directly: no list of x and list of y to
  /// build, and the tooltip gets the measure back.
  List<ChartLayer> get _layers => [
    for (final (index, strain) in _strains.indexed) ...[
      ScatterLayer.from(
        _measures[index],
        key: strain.name,
        x: (measure) => measure.time,
        y: (measure) => measure.cells,
        color: strain.color.withValues(alpha: 0.5),
        radius: 3,
      ),
      LineLayer.from(
        _model(strain),
        key: '${strain.name} model',
        label: strain.name,
        x: (measure) => measure.time,
        y: (measure) => measure.cells,
        color: strain.color,
      ),
    ],
  ];

  static Widget _tooltip(BuildContext context, ChartHit hit) {
    final (:time, :cells) = hit.item! as _Measure;
    final hour =
        '${time.hour.toString().padLeft(2, '0')}:'
        '${time.minute.toString().padLeft(2, '0')}';
    final measured = !hit.layerKey.toString().endsWith('model');
    return Text(
      '${hit.layerKey}${measured ? ', measured' : ''}\n'
      '$hour: ${formatScientific(cells)} cells/mL',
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
                onPressed: () => setState(() => _logScale = !_logScale),
                icon: const Icon(Icons.swap_vert),
                label: Text(_logScale ? 'Linear' : 'Log'),
              ),
              FilledButton.tonalIcon(
                onPressed: () => setState(() => _measures = _takeMeasures()),
                icon: const Icon(Icons.refresh),
                label: const Text('New data'),
              ),
              OutlinedButton.icon(
                onPressed: _controller.reset,
                icon: const Icon(Icons.zoom_out_map),
                label: const Text('Reset zoom'),
              ),
              const Text('Hover or tap a point (made-up data).'),
            ],
          ),
          const SizedBox(height: 12),
          ChartLegend(layers: layers),
          const SizedBox(height: 8),
          Expanded(
            child: Chart(
              coord: Cartesian(
                x: TimeScale.auto(),
                y: _logScale
                    ? LogScale.auto()
                    : LinearScale.auto(includeZero: true),
              ),
              axes: const [
                CartesianAxis.bottom(title: 'Time', grid: true),
                CartesianAxis.left(title: 'Cells per mL', grid: true),
              ],
              transition: const ChartTransition(
                duration: Duration(milliseconds: 800),
              ),
              controller: _controller,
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
