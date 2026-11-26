import 'package:flutter/painting.dart';

import 'core.dart';

/// Writes a tick value as a label, e.g. `(month) => months[month.round()]`.
typedef TickFormat = String Function(double tick);

const axisColor = Color(0xFF424242);
const gridColor = Color(0xFFE0E0E0);
const axisLabelStyle = TextStyle(color: axisColor, fontSize: 12);
const axisTitleStyle = TextStyle(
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
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();

void disposeLabels(List<TextPainter> labels) {
  for (final label in labels) {
    label.dispose();
  }
}

/// Draws [painter] with its center at [center], turned by [angle] radians.
void paintRotated(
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
