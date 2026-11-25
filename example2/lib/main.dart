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

/// A sine wave and noisy samples around it. "New data" draws other samples,
/// which will be the test bench for transitions.
class LineAndScatterScreen extends StatefulWidget {
  const LineAndScatterScreen({super.key});

  @override
  State<LineAndScatterScreen> createState() => _LineAndScatterScreenState();
}

class _LineAndScatterScreenState extends State<LineAndScatterScreen> {
  static final _xs = [for (var i = 0; i <= 60; i++) i / 6];
  static final _sine = [for (final x in _xs) sin(x)];

  final _random = Random();
  late List<double> _samples = _drawSamples();

  List<double> _drawSamples() => [
        for (final y in _sine) y + (_random.nextDouble() - 0.5) * 0.6,
      ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Line + scatter')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Chart(
          coord: const Cartesian(
            x: LinearScale(0, 10),
            y: LinearScale(-1.5, 1.5),
          ),
          axes: const [CartesianAxis.bottom(), CartesianAxis.left()],
          layers: [
            LineLayer(
              key: 'sine',
              x: _xs,
              y: _sine,
              color: Colors.blue,
              strokeWidth: 3,
            ),
            ScatterLayer(
              key: 'samples',
              x: _xs,
              y: _samples,
              color: Colors.red,
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => setState(() => _samples = _drawSamples()),
        icon: const Icon(Icons.refresh),
        label: const Text('New data'),
      ),
    );
  }
}
