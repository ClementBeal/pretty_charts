import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

void main() => runApp(const Example2App());

class Example2App extends StatelessWidget {
  const Example2App({super.key});

  @override
  Widget build(BuildContext context) => const MaterialApp(
    title: 'pretty_charts next',
    home: LineAndScatterScreen(),
  );
}

/// A curve and noisy samples around it.
///
/// "Next curve" switches to a curve with another number of points, to see the
/// line morph. "New data" draws other samples, to see the points move.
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
      f: (x) => x.round().isEven ? -1 : 1,
    ),
  ];

  /// The samples always have the same x, so they can move from one curve to
  /// the next.
  static final _sampleXs = [for (var i = 0; i <= 60; i++) i / 6];

  final _random = Random();
  var _curveIndex = 0;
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
  Widget build(BuildContext context) {
    final curveXs = _curveXs;
    return Scaffold(
      appBar: AppBar(title: Text('Line + scatter: ${_curve.name}')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Chart(
          coord: const Cartesian(
            x: LinearScale(0, 10),
            y: LinearScale(-1.5, 1.5),
          ),
          axes: const [CartesianAxis.bottom(), CartesianAxis.left()],
          transition: const ChartTransition(
            duration: Duration(milliseconds: 800),
          ),
          layers: [
            LineLayer(
              key: 'curve',
              x: curveXs,
              y: [for (final x in curveXs) _curve.f(x)],
              color: Colors.blue,
              strokeWidth: 3,
            ),
            ScatterLayer(
              key: 'samples',
              x: _sampleXs,
              y: _samples,
              color: Colors.red,
            ),
          ],
        ),
      ),
      floatingActionButton: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton.extended(
            heroTag: 'samples',
            onPressed: () => setState(() => _samples = _drawSamples()),
            icon: const Icon(Icons.refresh),
            label: const Text('New data'),
          ),
          const SizedBox(width: 12),
          FloatingActionButton.extended(
            heroTag: 'curve',
            onPressed: _nextCurve,
            icon: const Icon(Icons.show_chart),
            label: const Text('Next curve'),
          ),
        ],
      ),
    );
  }
}
