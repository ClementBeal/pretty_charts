// Measures how long the chart takes to draw frames, with many points.
//
// Run it in profile mode, the only one with release-like performance that
// still reports timings:
//
//   flutter run --profile -d macos -t lib/benchmark.dart
//
// It runs every scenario, prints a table and quits.

import 'dart:io';
import 'dart:math';
import 'dart:ui';

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

void main() => runApp(const MaterialApp(home: BenchmarkScreen()));

enum _Kind { line, scatter }

enum _Action { zoom, transition, polarMorph, hitTest }

typedef _Scenario = ({_Kind kind, int pointCount, _Action action});

/// Durations of the frames of one phase, in milliseconds: on the UI thread
/// (build, layout, paint) and on the raster thread (drawing on the GPU).
typedef _Durations = ({List<double> ui, List<double> raster});

class BenchmarkScreen extends StatefulWidget {
  const BenchmarkScreen({super.key});

  @override
  State<BenchmarkScreen> createState() => _BenchmarkScreenState();
}

class _BenchmarkScreenState extends State<BenchmarkScreen> {
  static const _pointCounts = [1000, 10000, 100000];

  /// A frame must take less than this for 60 frames per second.
  static const _frameBudget = 1000 / 60;

  /// Frame timings arrive in batches: waiting this long after the last frame
  /// makes sure they have all arrived, and that the next phase starts idle.
  static const _settleTime = Duration(milliseconds: 1500);

  static const _zoomFrames = 120;
  static const _transitionDuration = Duration(milliseconds: 1000);
  static const _hitTestCount = 200;

  final _random = Random(42);
  final _chartKey = GlobalKey();
  final _controller = ChartController();
  final _timings = <FrameTiming>[];

  _Scenario? _scenario;
  var _dataVersion = 0;
  var _polar = false;
  var _status = 'Starting…';

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_timings.addAll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _runAll());
  }

  Future<void> _runAll() async {
    final scenarios = [
      for (final pointCount in _pointCounts)
        for (final (kind, action) in const [
          (_Kind.line, _Action.zoom),
          (_Kind.scatter, _Action.zoom),
          (_Kind.line, _Action.transition),
          (_Kind.scatter, _Action.transition),
          (_Kind.line, _Action.polarMorph),
          (_Kind.scatter, _Action.hitTest),
        ])
          (kind: kind, pointCount: pointCount, action: action),
    ];
    final size = _chartKey.currentContext!.size!;
    final rows = <String>[];
    for (final scenario in scenarios) {
      rows.add(await _run(scenario));
    }

    // ignore: avoid_print
    print(
      '\nChart of ${size.width.round()}×${size.height.round()} logical pixels, '
      'times in ms (average / 90th percentile / max), '
      'janky = frames over ${_frameBudget.toStringAsFixed(1)} ms\n\n'
      '| points | layer | first frame UI | action | UI thread | raster | janky |\n'
      '|---|---|---|---|---|---|---|\n'
      '${rows.join('\n')}\n',
    );
    exit(0);
  }

  Future<String> _run(_Scenario scenario) async {
    final (:kind, :pointCount, :action) = scenario;
    setState(() {
      _status = '$pointCount points, ${kind.name}, ${action.name}';
      _scenario = scenario;
      _dataVersion = 0;
      _polar = false;
    });
    _controller.jumpTo(null);
    final firstFrames = await _record(() async {});

    final String measured;
    switch (action) {
      case _Action.zoom:
        final durations = await _record(_zoom);
        measured = _describeFrames(durations);
      case _Action.transition:
        final durations = await _record(() async {
          setState(() => _dataVersion++);
          await Future<void>.delayed(_transitionDuration);
        });
        measured = _describeFrames(durations);
      case _Action.polarMorph:
        final durations = await _record(() async {
          setState(() => _polar = true);
          await Future<void>.delayed(_transitionDuration);
        });
        measured = _describeFrames(durations);
      case _Action.hitTest:
        measured = _hitTest();
    }
    final firstFrame = firstFrames.ui.isEmpty
        ? double.nan
        : firstFrames.ui.reduce(max);
    return '| $pointCount | ${kind.name} | ${firstFrame.toStringAsFixed(1)} '
        '| ${action.name} | $measured |';
  }

  /// The frames drawn while [act] runs, once their timings have arrived.
  Future<_Durations> _record(Future<void> Function() act) async {
    _timings.clear();
    await act();
    await Future<void>.delayed(_settleTime);
    final durations = (
      ui: [for (final timing in _timings) _milliseconds(timing.buildDuration)],
      raster: [
        for (final timing in _timings) _milliseconds(timing.rasterDuration),
      ],
    );
    _timings.clear();
    return durations;
  }

  /// Zooms in to 10% of the data and back out, one step per frame, like a
  /// pinch.
  Future<void> _zoom() async {
    final pointCount = _scenario!.pointCount;
    for (var frame = 0; frame < _zoomFrames; frame++) {
      await SchedulerBinding.instance.endOfFrame;
      final zoomedIn = sin(pi * frame / _zoomFrames);
      final halfWidth = pointCount / 2 * (1 - 0.9 * zoomedIn);
      _controller.jumpTo(
        Cartesian(
          x: LinearScale(
            pointCount / 2 - halfWidth,
            pointCount / 2 + halfWidth,
          ),
          y: const LinearScale(-2, 2),
        ),
      );
    }
    await SchedulerBinding.instance.endOfFrame;
  }

  /// Average time to find the item under random pointer positions.
  String _hitTest() {
    final chart = _findRenderChart(
      _chartKey.currentContext!.findRenderObject()!,
    )!;
    final area = chart.plotArea;
    final stopwatch = Stopwatch()..start();
    for (var i = 0; i < _hitTestCount; i++) {
      chart.hitAt(
        Offset(
          area.left + _random.nextDouble() * area.width,
          area.top + _random.nextDouble() * area.height,
        ),
      );
    }
    final average = stopwatch.elapsedMicroseconds / 1000 / _hitTestCount;
    return '${average.toStringAsFixed(2)} per lookup | | ';
  }

  static RenderChart? _findRenderChart(RenderObject root) {
    if (root is RenderChart) return root;
    RenderChart? found;
    root.visitChildren((child) => found ??= _findRenderChart(child));
    return found;
  }

  static double _milliseconds(Duration duration) =>
      duration.inMicroseconds / 1000;

  static String _describeFrames(_Durations durations) {
    String stats(List<double> values) {
      if (values.isEmpty) return '-';
      final sorted = [...values]..sort();
      final average = values.reduce((a, b) => a + b) / values.length;
      final p90 =
          sorted[(sorted.length * 0.9).floor().clamp(0, sorted.length - 1)];
      return '${average.toStringAsFixed(1)} / ${p90.toStringAsFixed(1)} '
          '/ ${sorted.last.toStringAsFixed(1)}';
    }

    var janky = 0;
    for (var i = 0; i < durations.ui.length; i++) {
      if (durations.ui[i] > _frameBudget ||
          durations.raster[i] > _frameBudget) {
        janky++;
      }
    }
    return '${stats(durations.ui)} | ${stats(durations.raster)} '
        '| $janky of ${durations.ui.length}';
  }

  /// A noisy sine over 0..[pointCount]; each data version shifts it.
  List<ChartLayer> _layers(_Scenario scenario) {
    final (:kind, :pointCount, action: _) = scenario;
    final dataRandom = Random(_dataVersion);
    final x = [for (var i = 0; i < pointCount; i++) i.toDouble()];
    final y = [
      for (var i = 0; i < pointCount; i++)
        sin(i / pointCount * 20 + _dataVersion) +
            (dataRandom.nextDouble() - 0.5) * 0.5,
    ];
    return [
      switch (kind) {
        _Kind.line => LineLayer(key: 'data', x: x, y: y, color: Colors.blue),
        _Kind.scatter => ScatterLayer(
          key: 'data',
          x: x,
          y: y,
          color: Colors.blue,
          radius: 2,
        ),
      },
    ];
  }

  @override
  Widget build(BuildContext context) {
    final scenario = _scenario;
    final pointCount = scenario?.pointCount ?? 1;
    return Scaffold(
      body: Column(
        children: [
          Padding(padding: const EdgeInsets.all(8), child: Text(_status)),
          Expanded(
            child: SizedBox.expand(
              key: _chartKey,
              child: scenario == null
                  ? null
                  // A new chart for each scenario: no transition from the
                  // previous one.
                  : Chart(
                      key: ValueKey(scenario),
                      coord: _polar
                          ? Polar(
                              angle: LinearScale(0, pointCount.toDouble()),
                              radius: const LinearScale(-2, 2),
                            )
                          : Cartesian(
                              x: LinearScale(0, pointCount.toDouble()),
                              y: const LinearScale(-2, 2),
                            ),
                      axes: const [
                        CartesianAxis.bottom(),
                        CartesianAxis.left(),
                      ],
                      controller: _controller,
                      transition: const ChartTransition(
                        duration: _transitionDuration,
                      ),
                      layers: _layers(scenario),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
