import 'dart:math' as math;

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
    final (cos, sin) = (math.cos(angle).abs(), math.sin(angle).abs());
    final bounds = Rect.fromCenter(
      center: center,
      width: label.width * cos + label.height * sin,
      height: label.width * sin + label.height * cos,
    );
    if (_take(bounds)) _paintRotated(canvas, label, center, angle);
  }

  bool _take(Rect area) {
    if (_taken.any(area.overlaps)) return false;
    _taken.add(area);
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
