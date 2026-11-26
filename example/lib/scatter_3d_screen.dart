import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts.dart';

/// Three clouds of points in space, and a spiral going up through them.
///
/// - "2D" / "3D": the points, seen from above, are a scatter of their x and
///   y; the camera tilts and they spread out in depth;
/// - "New sample": the points move to new places;
/// - "Color by height": each point takes the color of its z, from viridis;
/// - "Spiral": the line shows or hides;
/// - "Shadows": each point and the spiral cast a shadow on the walls
///   behind them, which shows where they are along each pair of axes;
/// - drag to turn the box, pinch or scroll to zoom, double-tap to go back;
/// - hover a point for its values: a point in front of another one wins.
class Scatter3DScreen extends StatefulWidget {
  const Scatter3DScreen({super.key});

  @override
  State<Scatter3DScreen> createState() => _Scatter3DScreenState();
}

/// A cloud of points around its center.
typedef _Cloud = ({String name, double x, double y, double z, Color color});

class _Scatter3DScreenState extends State<Scatter3DScreen> {
  static const _clouds = <_Cloud>[
    (name: 'Setosa', x: 0, y: 0, z: 0, color: Color(0xFF1F77B4)),
    (name: 'Versicolor', x: 4, y: 3, z: 2, color: Color(0xFFFF7F0E)),
    (name: 'Virginica', x: 1, y: 5, z: 5, color: Color(0xFF2CA02C)),
  ];

  static const _pointsPerCloud = 120;

  final _random = math.Random(7);
  var _is3D = true;
  var _byHeight = false;
  var _spiral = true;
  var _shadows = false;
  late var _samples = _drawSamples();

  /// x, y and z of the points of each cloud.
  List<({List<double> x, List<double> y, List<double> z})> _drawSamples() => [
    for (final cloud in _clouds)
      (
        x: [for (var i = 0; i < _pointsPerCloud; i++) cloud.x + _gaussian()],
        y: [for (var i = 0; i < _pointsPerCloud; i++) cloud.y + _gaussian()],
        z: [for (var i = 0; i < _pointsPerCloud; i++) cloud.z + _gaussian()],
      ),
  ];

  /// A number around 0, most often between -1 and 1.
  double _gaussian() =>
      math.sqrt(-2 * math.log(1 - _random.nextDouble())) *
      math.cos(2 * math.pi * _random.nextDouble()) *
      0.9;

  static Widget _tooltip(BuildContext context, ChartHit hit) => Text(
    '${hit.layerKey}\n'
    'x ${hit.x.toStringAsFixed(2)}, y ${hit.y.toStringAsFixed(2)}'
    '${hit.z == null ? '' : ', z ${hit.z!.toStringAsFixed(2)}'}',
  );

  @override
  Widget build(BuildContext context) {
    final heights = [for (final sample in _samples) ...sample.z];
    final (lowest, highest) = (
      heights.reduce(math.min),
      heights.reduce(math.max),
    );
    Color colorOf(double z) =>
        ColorScale.viridis.at((z - lowest) / (highest - lowest));

    const turns = 3;
    final spiral = [for (var i = 0; i <= turns * 60; i++) i / 60 * 2 * math.pi];
    final layers = <ChartLayer>[
      for (final (i, cloud) in _clouds.indexed)
        Scatter3DLayer(
          key: cloud.name,
          label: cloud.name,
          x: _samples[i].x,
          y: _samples[i].y,
          z: _samples[i].z,
          color: cloud.color,
          colors: _byHeight
              ? [for (final z in _samples[i].z) colorOf(z)]
              : null,
          radius: 3.5,
          shadows: _shadows,
        ),
      if (_spiral)
        Line3DLayer(
          key: 'spiral',
          label: 'Spiral',
          x: [for (final t in spiral) 1.5 + 3 * math.cos(t)],
          y: [for (final t in spiral) 2.5 + 3 * math.sin(t)],
          z: [for (final t in spiral) -1.5 + t / (2 * math.pi) * 2.5],
          color: const Color(0xFFD62728),
          strokeWidth: 2.5,
          shadows: _shadows,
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
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('2D')),
                  ButtonSegment(value: true, label: Text('3D')),
                ],
                selected: {_is3D},
                showSelectedIcon: false,
                onSelectionChanged: (selected) =>
                    setState(() => _is3D = selected.single),
              ),
              FilledButton.icon(
                onPressed: () => setState(() => _samples = _drawSamples()),
                icon: const Icon(Icons.shuffle),
                label: const Text('New sample'),
              ),
              FilterChip(
                label: const Text('Color by height'),
                selected: _byHeight,
                onSelected: (value) => setState(() => _byHeight = value),
              ),
              FilterChip(
                label: const Text('Shadows'),
                selected: _shadows,
                onSelected: (value) => setState(() => _shadows = value),
              ),
              FilterChip(
                label: const Text('Spiral'),
                selected: _spiral,
                onSelected: (value) => setState(() => _spiral = value),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ChartLegend(layers: layers),
          const SizedBox(height: 8),
          Expanded(
            child: Chart(
              transition: const ChartTransition(
                duration: Duration(milliseconds: 800),
              ),
              coord: _is3D
                  ? Cartesian3D(
                      x: LinearScale.auto(),
                      y: LinearScale.auto(),
                      z: LinearScale.auto(),
                    )
                  : Cartesian(x: LinearScale.auto(), y: LinearScale.auto()),
              axes: const [
                CartesianAxis.bottom(title: 'Sepal length', grid: true),
                CartesianAxis.left(title: 'Sepal width', grid: true),
                Cartesian3DAxis(
                  xTitle: 'Sepal length',
                  yTitle: 'Sepal width',
                  zTitle: 'Petal length',
                ),
              ],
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
