import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

/// A curve and noisy samples around it, to try the transitions and the zoom:
/// - "Next curve": the line morphs into a curve with another number of points,
///   and the y axis, computed from the data, animates to its new range;
/// - "New data": the samples move;
/// - "Hide samples" / "Show samples": the samples shrink to nothing or grow
///   back where they are;
/// - drag to pan, pinch or scroll to zoom, double-tap or "Reset zoom" to go
///   back;
/// - hover or tap a point for its values.
class LineAndScatterScreen extends StatefulWidget {
  const LineAndScatterScreen({super.key});

  @override
  State<LineAndScatterScreen> createState() => _LineAndScatterScreenState();
}

/// A function drawn with [pointCount] points between x = 0 and x = 10.
typedef _Curve = ({String name, int pointCount, double Function(double) f});

class _LineAndScatterScreenState extends State<LineAndScatterScreen> {
  static final List<_Curve> _curves = [
    (name: 'sine, 61 points', pointCount: 61, f: sin),
    (name: 'straight line, 2 points', pointCount: 2, f: (x) => 0.2 * x - 1),
    (
      name: 'damped cosine, 21 points',
      pointCount: 21,
      f: (x) => cos(x) * exp(-x / 6),
    ),
    (
      name: 'zigzag, 6 points',
      pointCount: 6,
      f: (x) => x.round().isEven ? -2 : 2,
    ),
  ];

  /// The samples always have the same x, so they can move from one curve to
  /// the next.
  static final _sampleXs = [for (var i = 0; i <= 60; i++) i / 6];

  final _controller = ChartController();
  final _random = Random();
  var _curveIndex = 0;
  var _showSamples = true;
  late List<double> _samples = _drawSamples();

  _Curve get _curve => _curves[_curveIndex];

  List<double> get _curveXs => [
    for (var i = 0; i < _curve.pointCount; i++)
      10 * i / (_curve.pointCount - 1),
  ];

  List<double> _drawSamples() => [
    for (final x in _sampleXs) _curve.f(x) + (_random.nextDouble() - 0.5) * 0.6,
  ];

  void _nextCurve() => setState(() {
    _curveIndex = (_curveIndex + 1) % _curves.length;
    _samples = _drawSamples();
  });

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final curveXs = _curveXs;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(_curve.name, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: _nextCurve,
                icon: const Icon(Icons.show_chart),
                label: const Text('Next curve'),
              ),
              FilledButton.tonalIcon(
                onPressed: () => setState(() => _samples = _drawSamples()),
                icon: const Icon(Icons.refresh),
                label: const Text('New data'),
              ),
              FilledButton.tonalIcon(
                onPressed: () => setState(() => _showSamples = !_showSamples),
                icon: Icon(
                  _showSamples ? Icons.visibility_off : Icons.visibility,
                ),
                label: Text(_showSamples ? 'Hide samples' : 'Show samples'),
              ),
              OutlinedButton.icon(
                onPressed: _controller.reset,
                icon: const Icon(Icons.zoom_out_map),
                label: const Text('Reset zoom'),
              ),
              const Text(
                'Drag to pan, pinch or scroll to zoom, double-tap to reset.',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Chart(
              coord: Cartesian(
                x: const LinearScale(0, 10),
                y: LinearScale.auto(),
              ),
              axes: const [CartesianAxis.bottom(), CartesianAxis.left()],
              transition: const ChartTransition(
                duration: Duration(milliseconds: 800),
              ),
              controller: _controller,
              interactive: true,
              tooltipBuilder: (context, hit) => Text(
                '${hit.layerKey}: '
                '${hit.x.toStringAsFixed(2)}, ${hit.y.toStringAsFixed(2)}',
              ),
              layers: [
                LineLayer(
                  key: 'curve',
                  x: curveXs,
                  y: [for (final x in curveXs) _curve.f(x)],
                  color: Colors.blue,
                  strokeWidth: 3,
                ),
                if (_showSamples)
                  ScatterLayer(
                    key: 'samples',
                    x: _sampleXs,
                    y: _samples,
                    color: Colors.red,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
