import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

/// Hills and valleys of a surface, as a contour plot: the "peaks" function
/// of MATLAB, two hills and a valley.
///
/// - "Move the hills": the hills and the valley slide and change shape;
/// - "Lines only" / "Filled": the regions between the levels empty and
///   fill;
/// - about 4, 8, 16 or 32 levels, at round values: 3, 8, 15 or 30 here,
///   with the time it takes to work them out;
/// - the color scale changes in turn: viridis, magma, blue to red;
/// - hover a line for its level, a region for its range;
/// - scroll or pinch to zoom, drag to move, double-tap to go back.
class ContourScreen extends StatefulWidget {
  const ContourScreen({super.key});

  @override
  State<ContourScreen> createState() => _ContourScreenState();
}

class _ContourScreenState extends State<ContourScreen> {
  var _filled = true;
  var _shifted = false;
  var _levelCount = 8;
  var _scale = 0;

  static const _scales = [
    ('Viridis', ColorScale.viridis),
    ('Magma', ColorScale.magma),
    ('Blue to red', ColorScale.blueRed),
  ];

  static double _peaks(double x, double y) =>
      3 * math.pow(1 - x, 2) * math.exp(-x * x - math.pow(y + 1, 2)) -
      10 *
          (x / 5 - math.pow(x, 3) - math.pow(y, 5)) *
          math.exp(-x * x - y * y) -
      math.exp(-math.pow(x + 1, 2) - y * y) / 3;

  static Widget _tooltip(BuildContext context, ChartHit hit) =>
      switch (hit.item) {
        final double level => Text('Level ${level.toStringAsFixed(1)}'),
        (min: final double min, max: final double max) => Text(
          min.isInfinite
              ? 'Below ${max.toStringAsFixed(1)}'
              : max.isInfinite
              ? 'Above ${min.toStringAsFixed(1)}'
              : 'From ${min.toStringAsFixed(1)} to ${max.toStringAsFixed(1)}',
        ),
        _ => const SizedBox.shrink(),
      };

  @override
  Widget build(BuildContext context) {
    final (scaleName, colorScale) = _scales[_scale];
    final layer = ContourLayer.function(
      _shifted ? (x, y) => _peaks(y * 0.8 - 0.4, x * 0.8 + 0.3) : _peaks,
      key: 'peaks',
      x: (min: -3, max: 3),
      y: (min: -3, max: 3),
      levelCount: _levelCount,
      colorScale: colorScale,
      filled: _filled,
      lineWidth: _filled ? 1 : 1.5,
      lineLabels: true,
    );
    // Once more than the chart does, to show how long it takes: the values
    // of the grid, then the regions and lines, for the labels.
    final watch = Stopwatch()..start();
    layer.build();
    final buildTime = watch.elapsedMicroseconds / 1000;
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
                onPressed: () => setState(() => _shifted = !_shifted),
                icon: const Icon(Icons.terrain),
                label: const Text('Move the hills'),
              ),
              FilledButton.tonalIcon(
                onPressed: () => setState(() => _filled = !_filled),
                icon: Icon(
                  _filled ? Icons.show_chart : Icons.format_color_fill,
                ),
                label: Text(_filled ? 'Lines only' : 'Filled'),
              ),
              SegmentedButton<int>(
                segments: [
                  for (final count in const [4, 8, 16, 32])
                    ButtonSegment(value: count, label: Text('~$count levels')),
                ],
                selected: {_levelCount},
                showSelectedIcon: false,
                onSelectionChanged: (selected) =>
                    setState(() => _levelCount = selected.single),
              ),
              FilledButton.tonalIcon(
                onPressed: () =>
                    setState(() => _scale = (_scale + 1) % _scales.length),
                icon: const Icon(Icons.palette),
                label: Text(scaleName),
              ),
              Text(
                '${layer.contourLevels.length} levels on a 100 × 100 grid, '
                'worked out in ${buildTime.toStringAsFixed(1)} ms',
              ),
            ],
          ),
          const SizedBox(height: 12),
          ColorBar.of(layer),
          const SizedBox(height: 8),
          Expanded(
            child: Chart(
              transition: const ChartTransition(
                duration: Duration(milliseconds: 1000),
              ),
              coord: const Cartesian(
                x: LinearScale(-3, 3),
                y: LinearScale(-3, 3),
              ),
              axes: [
                CartesianAxis.bottom(title: 'x'),
                CartesianAxis.left(title: 'y'),
              ],
              interactive: true,
              tooltipBuilder: _tooltip,
              layers: [layer],
            ),
          ),
        ],
      ),
    );
  }
}
