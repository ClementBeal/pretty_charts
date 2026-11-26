import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'axis_labels.dart';
import 'contour_layer.dart';
import 'core.dart';
import 'linear_scale.dart';

/// What the colors of a [ContourLayer] stand for: a bar from its smallest
/// value to its largest, cut at its levels into the colors of its regions,
/// with the levels written under it.
///
/// Like a `ChartLegend`, it is a widget of its own, placed anywhere around
/// the chart:
///
/// ```dart
/// Column(children: [
///   ColorBar.of(layer),
///   Expanded(child: Chart(layers: [layer], ...)),
/// ])
/// ```
class ColorBar extends StatelessWidget {
  /// [colors] has one color more than [levels]: below the lowest level, then
  /// above each one.
  const ColorBar({
    super.key,
    required this.range,
    required this.levels,
    required this.colors,
    this.width = 280,
    this.format,
  });

  /// The colors and levels of [layer].
  ColorBar.of(ContourLayer layer, {super.key, this.width = 280, this.format})
      : range = layer.valueRange ?? (min: 0, max: 1),
        levels = layer.contourLevels,
        colors = layer.bandColors;

  /// From one end of the bar to the other.
  final DataRange range;

  /// Where the bar changes color, in ascending order.
  final List<double> levels;

  final List<Color> colors;

  /// In pixels.
  final double width;

  /// Writes a level; like the ticks of an axis when null.
  final TickFormat? format;

  static const _barHeight = 12.0;
  static const _gap = 4.0;

  @override
  Widget build(BuildContext context) {
    final line = layoutText('0', axisLabelStyle);
    final height = _barHeight + _gap + line.height;
    line.dispose();
    return CustomPaint(
      size: Size(width, height),
      painter: _ColorBarPainter(range, levels, colors, format),
    );
  }
}

class _ColorBarPainter extends CustomPainter {
  _ColorBarPainter(this.range, this.levels, this.colors, this.format);

  final DataRange range;
  final List<double> levels;
  final List<Color> colors;
  final TickFormat? format;

  @override
  void paint(Canvas canvas, Size size) {
    final span = range.max - range.min;
    double at(double value) =>
        span == 0 ? size.width / 2 : (value - range.min) / span * size.width;

    for (var band = 0; band < colors.length; band++) {
      final low = band == 0 ? range.min : levels[band - 1];
      final high = band == levels.length ? range.max : levels[band];
      canvas.drawRect(
        Rect.fromLTRB(at(low), 0, at(high), ColorBar._barHeight),
        Paint()..color = colors[band],
      );
    }

    final texts = format == null
        ? const LinearScale(0, 1).tickLabels(levels)
        : levels.map(format!).toList();
    final labels = LabelCanvas(canvas);
    for (final (i, level) in levels.indexed) {
      final label = layoutText(texts[i], axisLabelStyle);
      // Centered under its level, within the bar.
      final left = (at(level) - label.width / 2)
          .clamp(0.0, size.width - label.width)
          .toDouble();
      labels.paintAt(label, Offset(left, ColorBar._barHeight + ColorBar._gap));
      label.dispose();
    }
  }

  @override
  bool shouldRepaint(_ColorBarPainter oldDelegate) =>
      oldDelegate.range != range ||
      !listEquals(oldDelegate.levels, levels) ||
      !listEquals(oldDelegate.colors, colors) ||
      oldDelegate.format != format;
}
