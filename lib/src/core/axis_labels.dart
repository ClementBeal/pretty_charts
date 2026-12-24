import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/painting.dart';

import 'core.dart';

/// Writes a tick value as a label, e.g. `(month) => months[month.round()]`.
typedef TickFormat = String Function(double tick);

/// The colors of what surrounds the data: axes, grid and tooltip, and the font
/// of all the texts. Pass it to
/// [Chart.theme] and [ColorBar.theme]; the dark one suits a dark background.
@immutable
class ChartTheme {
  const ChartTheme({
    required this.axis,
    required this.grid,
    required this.tooltipBackground,
    required this.tooltipText,
    this.fontFamily,
  });

  static const light = ChartTheme(
    axis: Color(0xFF424242),
    grid: Color(0xFFE0E0E0),
    tooltipBackground: Color(0xE6212121),
    tooltipText: Color(0xFFFFFFFF),
  );

  static const dark = ChartTheme(
    axis: Color(0xFFBDBDBD),
    grid: Color(0xFF424242),
    tooltipBackground: Color(0xE6EEEEEE),
    tooltipText: Color(0xFF212121),
  );

  final Color axis;
  final Color grid;
  final Color tooltipBackground;
  final Color tooltipText;

  /// The font of the texts painted in the chart, or null for the default one
  /// of the platform. The tooltip, made of widgets, has the font of the app.
  final String? fontFamily;

  /// The theme of the chart being painted. The axes read it while a chart
  /// paints: painting is synchronous, so the previous theme comes back
  /// right after.
  static ChartTheme current = light;

  /// Calls [paint] with [theme] as the [current] one.
  static T paintWith<T>(ChartTheme theme, T Function() paint) {
    final previous = current;
    current = theme;
    try {
      return paint();
    } finally {
      current = previous;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ChartTheme &&
      other.axis == axis &&
      other.grid == grid &&
      other.tooltipBackground == tooltipBackground &&
      other.tooltipText == tooltipText &&
      other.fontFamily == fontFamily;

  @override
  int get hashCode =>
      Object.hash(axis, grid, tooltipBackground, tooltipText, fontFamily);
}

Color get axisColor => ChartTheme.current.axis;
Color get gridColor => ChartTheme.current.grid;
TextStyle get axisLabelStyle => TextStyle(color: axisColor, fontSize: 12);
TextStyle get axisTitleStyle => TextStyle(
      color: axisColor,
      fontSize: 12,
      fontWeight: FontWeight.w600,
    );

/// One laid out label per tick of [scale], written with [format], or by
/// default by the scale itself. Call [disposeLabels] once they are painted.
List<TextPainter> layoutLabels(
  List<double> ticks,
  Scale scale,
  TickFormat? format,
) =>
    [
      for (final text
          in format == null ? scale.tickLabels(ticks) : ticks.map(format))
        layoutText(text, axisLabelStyle),
    ];

TextPainter layoutText(String text, TextStyle style) => TextPainter(
      text: TextSpan(
        text: text,
        style: style.copyWith(fontFamily: ChartTheme.current.fontFamily),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

void disposeLabels(List<TextPainter> labels) {
  for (final label in labels) {
    label.dispose();
  }
}

/// Paints labels where there is still room for them, so that none covers
/// another: as a morph squeezes an axis, the labels that no longer fit are
/// left out.
class LabelCanvas {
  LabelCanvas(this.canvas);

  final Canvas canvas;
  final _taken = <Rect>[];

  /// Paints [label] beyond [anchor] in [direction], a unit vector: the side
  /// of the label closest to the anchor touches it. Below the anchor, the
  /// label is centered under it; on its left, the label ends at it.
  ///
  /// Returns whether it painted it: not when it would cover another label.
  bool paintBeside(TextPainter label, Offset anchor, Offset direction) =>
      paintAt(
        label,
        anchor +
            Offset(
              (direction.dx - 1) * label.width / 2,
              (direction.dy - 1) * label.height / 2,
            ),
      );

  /// Paints [label] with its top left corner at [topLeft].
  bool paintAt(TextPainter label, Offset topLeft) {
    if (!_take(topLeft & label.size)) return false;
    label.paint(canvas, topLeft);
    return true;
  }

  /// Paints [label] with its center at [center], turned by [angle] radians.
  void paintRotated(TextPainter label, Offset center, double angle) {
    // Cut along the text into pieces as long as it is high: the bounds of the
    // whole text would also take the empty corners on both sides of it.
    final direction = Offset(math.cos(angle), math.sin(angle));
    final (cos, sin) = (direction.dx.abs(), direction.dy.abs());
    final count = math.max(1, (label.width / label.height).ceil());
    final length = label.width / count;
    final pieces = [
      for (var i = 0; i < count; i++)
        Rect.fromCenter(
          center: center + direction * (length * (i + 0.5) - label.width / 2),
          width: length * cos + label.height * sin,
          height: length * sin + label.height * cos,
        ),
    ];
    if (_takeAll(pieces)) _paintRotated(canvas, label, center, angle);
  }

  bool _take(Rect area) => _takeAll([area]);

  bool _takeAll(List<Rect> areas) {
    if (areas.any((area) => _taken.any(area.overlaps))) return false;
    _taken.addAll(areas);
    return true;
  }
}

/// The direction from [from] to [to] on screen, as a unit vector, or null
/// when they are the same pixel or one of them cannot be placed.
Offset? directionBetween(Offset from, Offset to) {
  final difference = to - from;
  if (!difference.isFinite || difference.distance == 0) return null;
  return difference / difference.distance;
}

/// The angle of [direction] turned by half a turn if needed so that text
/// along it is never upside down: between -π/2 (read from bottom to top)
/// and π/2.
double readableAngle(Offset direction) {
  final angle = direction.direction;
  if (angle >= math.pi / 2) return angle - math.pi;
  if (angle < -math.pi / 2) return angle + math.pi;
  return angle;
}

/// Draws [painter] with its center at [center], turned by [angle] radians.
void _paintRotated(
  Canvas canvas,
  TextPainter painter,
  Offset center,
  double angle,
) {
  canvas
    ..save()
    ..translate(center.dx, center.dy)
    ..rotate(angle);
  painter.paint(canvas, Offset(-painter.width / 2, -painter.height / 2));
  canvas.restore();
}
