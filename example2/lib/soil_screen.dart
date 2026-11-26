import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

/// The soil texture triangle: a soil is a mix of clay, sand and silt, and
/// its class depends on their shares. Each class is a region of the
/// triangle, and soil samples of a field are points on it.
///
/// - "Another field": new samples, the points moving to their new place;
/// - "Right triangle" / "Ternary": the same chart in a Cartesian, silt along
///   x and clay along y, sand being what remains: the triangle slides into a
///   right triangle and back;
/// - hover or tap a region for its class, a point for its sample;
/// - scroll or pinch to zoom into a smaller triangle, drag to move it,
///   double-tap to go back.
class SoilScreen extends StatefulWidget {
  const SoilScreen({super.key});

  @override
  State<SoilScreen> createState() => _SoilScreenState();
}

/// Shares of a soil, in percent, as the USDA gives the corners of its
/// classes: silt is what remains.
typedef _Mix = ({double clay, double sand});

typedef _SoilClass = ({String name, Color color, List<_Mix> corners});

class _SoilScreenState extends State<SoilScreen> {
  var _field = 0;
  var _ternary = true;

  /// The USDA classes, corner by corner.
  static const List<_SoilClass> _classes = [
    (
      name: 'Sand',
      color: Color(0xFFFBE3B5),
      corners: [
        (clay: 0, sand: 100),
        (clay: 10, sand: 90),
        (clay: 0, sand: 90),
      ],
    ),
    (
      name: 'Loamy sand',
      color: Color(0xFFF7D09A),
      corners: [
        (clay: 0, sand: 90),
        (clay: 10, sand: 90),
        (clay: 15, sand: 85),
        (clay: 0, sand: 70),
      ],
    ),
    (
      name: 'Sandy loam',
      color: Color(0xFFF2B880),
      corners: [
        (clay: 0, sand: 70),
        (clay: 15, sand: 85),
        (clay: 20, sand: 80),
        (clay: 20, sand: 53),
        (clay: 5, sand: 53),
        (clay: 5, sand: 45),
        (clay: 0, sand: 50),
      ],
    ),
    (
      name: 'Loam',
      color: Color(0xFFD9C89E),
      corners: [
        (clay: 28, sand: 45),
        (clay: 28, sand: 22),
        (clay: 5, sand: 45),
        (clay: 5, sand: 53),
        (clay: 20, sand: 53),
      ],
    ),
    (
      name: 'Silt loam',
      color: Color(0xFFC9DDA8),
      corners: [
        (clay: 0, sand: 50),
        (clay: 28, sand: 22),
        (clay: 28, sand: 0),
        (clay: 12, sand: 0),
        (clay: 12, sand: 8),
        (clay: 0, sand: 20),
      ],
    ),
    (
      name: 'Silt',
      color: Color(0xFFB2D8B4),
      corners: [
        (clay: 0, sand: 0),
        (clay: 0, sand: 20),
        (clay: 12, sand: 8),
        (clay: 12, sand: 0),
      ],
    ),
    (
      name: 'Sandy clay loam',
      color: Color(0xFFE8A98C),
      corners: [
        (clay: 20, sand: 80),
        (clay: 35, sand: 65),
        (clay: 35, sand: 45),
        (clay: 28, sand: 45),
        (clay: 20, sand: 53),
      ],
    ),
    (
      name: 'Clay loam',
      color: Color(0xFFCFAE9A),
      corners: [
        (clay: 40, sand: 45),
        (clay: 40, sand: 20),
        (clay: 28, sand: 20),
        (clay: 28, sand: 45),
      ],
    ),
    (
      name: 'Silty clay loam',
      color: Color(0xFFA9CFC6),
      corners: [
        (clay: 28, sand: 0),
        (clay: 28, sand: 20),
        (clay: 40, sand: 20),
        (clay: 40, sand: 0),
      ],
    ),
    (
      name: 'Sandy clay',
      color: Color(0xFFDB9A8A),
      corners: [
        (clay: 35, sand: 65),
        (clay: 35, sand: 45),
        (clay: 55, sand: 45),
      ],
    ),
    (
      name: 'Silty clay',
      color: Color(0xFF9DBBD3),
      corners: [(clay: 60, sand: 0), (clay: 40, sand: 0), (clay: 40, sand: 20)],
    ),
    (
      name: 'Clay',
      color: Color(0xFFB9A7CF),
      corners: [
        (clay: 55, sand: 45),
        (clay: 100, sand: 0),
        (clay: 60, sand: 0),
        (clay: 40, sand: 20),
        (clay: 40, sand: 45),
      ],
    ),
  ];

  /// Samples of field [field], spread around a mix of its own: every field
  /// gets the same samples each time.
  static List<_Mix> _samplesOf(int field) {
    final random = Random(field);
    // Three random parts out of 100.
    _Mix anyMix() {
      final (clay, sand, silt) = (
        random.nextDouble(),
        random.nextDouble(),
        random.nextDouble(),
      );
      final total = clay + sand + silt;
      return (clay: clay / total * 100, sand: sand / total * 100);
    }

    // The usual mix of the field, then each sample a little off it: a
    // weighted average of two mixes is a mix, inside the triangle.
    final usual = anyMix();
    return [
      for (var i = 0; i < 25; i++)
        if (anyMix() case final off)
          (
            clay: usual.clay * 0.8 + off.clay * 0.2,
            sand: usual.sand * 0.8 + off.sand * 0.2,
          ),
    ];
  }

  static double _siltOf(_Mix mix) => 100 - mix.clay - mix.sand;

  /// The middle of the area of [soil], where its name goes.
  static _Mix _middleOf(_SoilClass soil) {
    final corners = soil.corners;
    var (area, clay, sand) = (0.0, 0.0, 0.0);
    for (var i = 0; i < corners.length; i++) {
      final (a, b) = (corners[i], corners[(i + 1) % corners.length]);
      final cross = a.clay * b.sand - b.clay * a.sand;
      area += cross;
      clay += (a.clay + b.clay) * cross;
      sand += (a.sand + b.sand) * cross;
    }
    return (clay: clay / (3 * area), sand: sand / (3 * area));
  }

  static const _samplesKey = 'samples';

  List<ChartLayer> get _layers => [
    for (final soil in _classes)
      PolygonLayer.from(
        soil.corners,
        key: soil.name,
        label: soil.name,
        x: _siltOf,
        y: (mix) => mix.clay,
        // The grid shows through.
        color: soil.color.withValues(alpha: 0.8),
      ),
    TextLayer.from(
      _classes,
      key: 'names',
      x: (soil) => _siltOf(_middleOf(soil)),
      y: (soil) => _middleOf(soil).clay,
      text: (soil) => soil.name,
      color: const Color(0xFF5D4037),
      fontSize: 11,
    ),
    ScatterLayer.from(
      _samplesOf(_field),
      key: _samplesKey,
      x: _siltOf,
      y: (mix) => mix.clay,
      color: const Color(0xFF263238),
      radius: 3.5,
    ),
  ];

  static Widget _tooltip(BuildContext context, ChartHit hit) {
    if (hit.layerKey != _samplesKey) return Text('${hit.layerKey}');
    final mix = hit.item! as _Mix;
    String percent(double share) => '${share.toStringAsFixed(1)} %';
    return Text(
      'Sample ${hit.index + 1}\n'
      'Clay: ${percent(mix.clay)}\n'
      'Sand: ${percent(mix.sand)}\n'
      'Silt: ${percent(_siltOf(mix))}',
    );
  }

  static String _percent(double share) => '${share.round()} %';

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
                onPressed: () => setState(() => _field++),
                icon: const Icon(Icons.grass),
                label: const Text('Another field'),
              ),
              FilledButton.tonalIcon(
                onPressed: () => setState(() => _ternary = !_ternary),
                icon: const Icon(Icons.change_history),
                label: Text(_ternary ? 'Right triangle' : 'Ternary'),
              ),
              const Text(
                'Hover or tap a region or a sample (made-up samples).',
              ),
            ],
          ),
          const SizedBox(height: 12),
          ChartLegend(layers: layers),
          const SizedBox(height: 8),
          Expanded(
            child: Chart(
              coord: _ternary
                  ? const Ternary(total: 100)
                  : const Cartesian(
                      x: LinearScale(0, 100),
                      y: LinearScale(0, 100),
                    ),
              axes: const [
                TernaryAxis(
                  top: 'Clay',
                  left: 'Sand',
                  right: 'Silt',
                  formatLabel: _percent,
                ),
                CartesianAxis.bottom(
                  title: 'Silt',
                  formatLabel: _percent,
                  grid: true,
                ),
                CartesianAxis.left(
                  title: 'Clay',
                  formatLabel: _percent,
                  grid: true,
                ),
              ],
              transition: const ChartTransition(
                duration: Duration(milliseconds: 1000),
              ),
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
