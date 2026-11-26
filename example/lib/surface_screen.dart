import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts.dart';

/// The "peaks" function of MATLAB as a surface in 3D: two hills and a
/// valley.
///
/// - "2D" / "3D": the surface, seen from above, is the map of its colors;
///   the camera tilts and the map rises into hills, or flattens back;
/// - "Move the hills": the surface changes shape;
/// - the color scale changes in turn: viridis, magma, blue to red;
/// - "Mesh": lines along the grid of the surface;
/// - "Contours on the surface": lines where the surface crosses round
///   heights, as on a map of altitudes;
/// - "Contours on the floor": the same levels, drawn on the floor of the
///   box;
/// - "Perspective": the near corners look larger, or the edges stay
///   parallel;
/// - the cameras: from the front, from the side, from above, from below;
/// - drag to turn the box, pinch or scroll to zoom, double-tap to go back;
/// - hover a point of the surface for its height.
class SurfaceScreen extends StatefulWidget {
  const SurfaceScreen({super.key});

  @override
  State<SurfaceScreen> createState() => _SurfaceScreenState();
}

class _SurfaceScreenState extends State<SurfaceScreen> {
  var _is3D = true;
  var _shifted = false;
  var _scale = 0;
  var _mesh = false;
  var _contours = false;
  var _surfaceContours = false;
  var _perspective = true;
  var _camera = 0;

  static const _scales = [
    ('Viridis', ColorScale.viridis),
    ('Magma', ColorScale.magma),
    ('Blue to red', ColorScale.blueRed),
  ];

  static const _cameras = [
    ('Default', Camera()),
    ('Front', Camera(azimuth: -90, elevation: 15)),
    ('Side', Camera(azimuth: 0, elevation: 15)),
    ('Above', Camera(azimuth: -90, elevation: 89)),
    ('Below', Camera(azimuth: -45, elevation: -30)),
  ];

  static double _peaks(double x, double y) =>
      3 * math.pow(1 - x, 2) * math.exp(-x * x - math.pow(y + 1, 2)) -
      10 *
          (x / 5 - math.pow(x, 3) - math.pow(y, 5)) *
          math.exp(-x * x - y * y) -
      math.exp(-math.pow(x + 1, 2) - y * y) / 3;

  static Widget _tooltip(BuildContext context, ChartHit hit) => Text(
    'x ${hit.x.toStringAsFixed(2)}, y ${hit.y.toStringAsFixed(2)}'
    '${hit.z == null ? '' : '\nz ${hit.z!.toStringAsFixed(2)}'}',
  );

  @override
  Widget build(BuildContext context) {
    final (scaleName, colorScale) = _scales[_scale];
    final (_, camera) = _cameras[_camera];
    final function = _shifted
        ? (double x, double y) => _peaks(y * 0.8 - 0.4, x * 0.8 + 0.3)
        : _peaks;
    const range = (min: -3.0, max: 3.0);
    final surface = SurfaceLayer.function(
      function,
      key: 'peaks',
      x: range,
      y: range,
      resolution: _mesh ? 30 : 50,
      colorScale: colorScale,
      meshColor: _mesh ? const Color(0x59000000) : null,
      contours: _surfaceContours,
    );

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
                onPressed: () => setState(() => _shifted = !_shifted),
                icon: const Icon(Icons.terrain),
                label: const Text('Move the hills'),
              ),
              FilledButton.tonalIcon(
                onPressed: () =>
                    setState(() => _scale = (_scale + 1) % _scales.length),
                icon: const Icon(Icons.palette),
                label: Text(scaleName),
              ),
              FilterChip(
                label: const Text('Mesh'),
                selected: _mesh,
                onSelected: (value) => setState(() => _mesh = value),
              ),
              FilterChip(
                label: const Text('Contours on the surface'),
                selected: _surfaceContours,
                onSelected: (value) => setState(() => _surfaceContours = value),
              ),
              FilterChip(
                label: const Text('Contours on the floor'),
                selected: _contours,
                onSelected: (value) => setState(() => _contours = value),
              ),
              FilterChip(
                label: const Text('Perspective'),
                selected: _perspective,
                onSelected: (value) => setState(() => _perspective = value),
              ),
              SegmentedButton<int>(
                segments: [
                  for (final (i, (name, _)) in _cameras.indexed)
                    ButtonSegment(value: i, label: Text(name)),
                ],
                selected: {_camera},
                showSelectedIcon: false,
                onSelectionChanged: (selected) =>
                    setState(() => _camera = selected.single),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ColorBar.ofSurface(surface),
          const SizedBox(height: 8),
          Expanded(
            child: Chart(
              transition: const ChartTransition(
                duration: Duration(milliseconds: 1000),
              ),
              coord: _is3D
                  ? Cartesian3D(
                      x: const LinearScale(-3, 3),
                      y: const LinearScale(-3, 3),
                      z: LinearScale.auto(),
                      camera: Camera(
                        azimuth: camera.azimuth,
                        elevation: camera.elevation,
                        perspective: _perspective ? 0.3 : 0,
                      ),
                    )
                  : const Cartesian(
                      x: LinearScale(-3, 3),
                      y: LinearScale(-3, 3),
                    ),
              // Each kind of axis shows in its own coord, and fades with it.
              axes: const [
                CartesianAxis.bottom(title: 'x'),
                CartesianAxis.left(title: 'y'),
                Cartesian3DAxis(xTitle: 'x', yTitle: 'y', zTitle: 'z'),
              ],
              interactive: true,
              tooltipBuilder: _tooltip,
              layers: [
                if (_contours)
                  ContourLayer.function(
                    function,
                    key: 'contours',
                    x: range,
                    y: range,
                    filled: false,
                    colorScale: colorScale,
                  ),
                surface,
              ],
            ),
          ),
        ],
      ),
    );
  }
}
