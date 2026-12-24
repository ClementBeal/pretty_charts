import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'axis_labels.dart';
import 'color_scale.dart';
import 'contour_layer.dart';
import 'core.dart';
import 'linear_scale.dart';
import 'surface_layer.dart';

/// What the colors of a [ContourLayer] stand for: a bar from its smallest
/// value to its largest, cut at its levels into the colors of its regions,
/// with the levels written under it. Or what the colors of a [SurfaceLayer]
/// stand for: a bar blending through its colors, from its lowest height to
/// its highest, with round values written under it.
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
    this.theme = ChartTheme.light,
  }) : _blends = false;

  /// The colors and levels of [layer].
  ColorBar.of(
    ContourLayer layer, {
    super.key,
    this.width = 280,
    this.format,
    this.theme = ChartTheme.light,
  })  : range = layer.valueRange ?? (min: 0, max: 1),
        levels = layer.contourLevels,
        colors = layer.bandColors,
        _blends = false;

  /// A bar blending through [colorScale] from [range].min to [range].max,
  /// with about [tickCount] round values written under it, like the ticks
  /// of an axis.
  ColorBar.blend({
    super.key,
    required this.range,
    required ColorScale colorScale,
    int tickCount = 5,
    this.width = 280,
    this.format,
    this.theme = ChartTheme.light,
  })  : levels = _ticksWithin(range, tickCount),
        colors = colorScale.colors,
        _blends = true;

  /// The colors of the heights of [layer].
  ColorBar.ofSurface(
    SurfaceLayer layer, {
    Key? key,
    int tickCount = 5,
    double width = 280,
    TickFormat? format,
    ChartTheme theme = ChartTheme.light,
  }) : this.blend(
          key: key,
          range: layer.colorRange ?? layer.valueRange ?? (min: 0, max: 1),
          colorScale: layer.colorScale,
          tickCount: tickCount,
          width: width,
          format: format,
          theme: theme,
        );

  static List<double> _ticksWithin(DataRange range, int count) => [
        for (final tick in LinearScale(range.min, range.max).ticks(count))
          if (tick >= range.min && tick <= range.max) tick,
      ];

  /// From one end of the bar to the other.
  final DataRange range;

  /// Where the bar changes color, in ascending order; the values written
  /// under a bar that blends.
  final List<double> levels;

  /// The color of each band; or, for a bar that blends, the colors it
  /// blends through, evenly spread from one end to the other.
  final List<Color> colors;

  /// Whether the colors blend from one end of the bar to the other, instead
  /// of changing at the levels.
  final bool _blends;

  /// In pixels.
  final double width;

  /// Writes a level; like the ticks of an axis when null.
  final TickFormat? format;

  /// The color and the font of the values under the bar.
  final ChartTheme theme;

  static const _barHeight = 12.0;
  static const _gap = 4.0;

  @override
  Widget build(BuildContext context) {
    final line = ChartTheme.paintWith(
      theme,
      () => layoutText('0', axisLabelStyle),
    );
    final height = _barHeight + _gap + line.height;
    line.dispose();
    return CustomPaint(
      size: Size(width, height),
      painter: _ColorBarPainter(range, levels, colors, format, _blends, theme),
    );
  }
}

class _ColorBarPainter extends CustomPainter {
  _ColorBarPainter(
    this.range,
    this.levels,
    this.colors,
    this.format,
    this.blends,
    this.theme,
  );

  final DataRange range;
  final List<double> levels;
  final List<Color> colors;
  final TickFormat? format;
  final bool blends;
  final ChartTheme theme;

  @override
  void paint(Canvas canvas, Size size) =>
      ChartTheme.paintWith(theme, () => _paint(canvas, size));

  void _paint(Canvas canvas, Size size) {
    final span = range.max - range.min;
    double at(double value) =>
        span == 0 ? size.width / 2 : (value - range.min) / span * size.width;

    if (blends) {
      final bar = Rect.fromLTWH(0, 0, size.width, ColorBar._barHeight);
      canvas.drawRect(
        bar,
        Paint()
          ..shader = LinearGradient(
            colors: colors.length == 1 ? [colors[0], colors[0]] : colors,
          ).createShader(bar),
      );
    }
    for (var band = 0; !blends && band < colors.length; band++) {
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
      oldDelegate.format != format ||
      oldDelegate.blends != blends ||
      oldDelegate.theme != theme;
}
