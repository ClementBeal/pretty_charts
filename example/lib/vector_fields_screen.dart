import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts.dart';

/// Vector fields, as arrows and as the lines they flow along:
/// - pick a field: a whirl, a saddle, the field around two charges, waves;
/// - the arrows are colored by how strong the field is;
/// - hover an arrow for its vector.
class VectorFieldsScreen extends StatefulWidget {
  const VectorFieldsScreen({super.key});

  @override
  State<VectorFieldsScreen> createState() => _VectorFieldsScreenState();
}

class _VectorFieldsScreenState extends State<VectorFieldsScreen> {
  var _field = _fields.first;

  static final _fields = <(String, VectorField)>[
    ('Whirl', (x, y) => (-y - 0.3 * x, x - 0.3 * y)),
    ('Saddle', (x, y) => (x, -y)),
    ('Two charges', _charges),
    ('Waves', (x, y) => (math.cos(y * 2), math.sin(x * 2))),
  ];

  /// The electric field around a positive charge on the left and a negative
  /// one on the right.
  static (double, double) _charges(double x, double y) {
    var (u, v) = (0.0, 0.0);
    for (final (cx, sign) in [(-1.0, 1.0), (1.0, -1.0)]) {
      final (dx, dy) = (x - cx, y);
      final distance = math.max(0.15, math.sqrt(dx * dx + dy * dy));
      final strength = sign / (distance * distance * distance);
      u += dx * strength;
      v += dy * strength;
    }
    return (u, v);
  }

  static const _range = (min: -2.5, max: 2.5);

  static Widget _tooltip(BuildContext context, ChartHit hit) =>
      Text(switch (hit.item) {
        (x: _, y: _, u: final double u, v: final double v) =>
          '(${u.toStringAsFixed(2)}, ${v.toStringAsFixed(2)})',
        _ => '${hit.x.toStringAsFixed(2)}, ${hit.y.toStringAsFixed(2)}',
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
    final (_, field) = _field;
    final arrows = QuiverLayer.function(
      field,
      key: 'arrows',
      x: _range,
      y: _range,
      resolution: 17,
      colorScale: ColorScale.viridis,
    );
    const coord = Cartesian(
      x: LinearScale(-2.7, 2.7),
      y: LinearScale(-2.7, 2.7),
    );
    const axes = [
      CartesianAxis.bottom(title: 'x'),
      CartesianAxis.left(title: 'y'),
    ];
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SegmentedButton<(String, VectorField)>(
            segments: [
              for (final field in _fields)
                ButtonSegment(value: field, label: Text(field.$1)),
            ],
            selected: {_field},
            showSelectedIcon: false,
            onSelectionChanged: (selected) =>
                setState(() => _field = selected.single),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: _panel(
                    'Arrows, colored by strength',
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ColorBar.blend(
                          range: arrows.magnitudeRange ?? (min: 0, max: 1),
                          colorScale: ColorScale.viridis,
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          child: AspectRatio(
                            aspectRatio: 1,
                            child: Chart(
                              coord: coord,
                              axes: axes,
                              transition: const ChartTransition(
                                duration: Duration(milliseconds: 600),
                              ),
                              tooltipBuilder: _tooltip,
                              layers: [arrows],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                Expanded(
                  child: _panel(
                    'The lines it flows along',
                    AspectRatio(
                      aspectRatio: 1,
                      child: Chart(
                        coord: coord,
                        axes: axes,
                        transition: const ChartTransition(
                          duration: Duration(milliseconds: 600),
                        ),
                        layers: [
                          StreamlineLayer.function(
                            field,
                            key: 'lines',
                            x: _range,
                            y: _range,
                            color: const Color(0xFF3B528B),
                            density: 1.2,
                          ),
                        ],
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
