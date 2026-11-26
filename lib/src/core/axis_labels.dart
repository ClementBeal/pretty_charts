import 'dart:math' as math;

import 'package:flutter/painting.dart';

/// Writes a tick value as a label, e.g. `(month) => months[month.round()]`.
typedef TickFormat = String Function(double tick);

const axisColor = Color(0xFF424242);
const axisLabelStyle = TextStyle(color: axisColor, fontSize: 12);

/// One laid out label per tick, written with [format], or by default with
/// just enough decimals to tell two ticks apart. Call [disposeLabels] once
/// they are painted.
List<TextPainter> layoutLabels(List<double> ticks, TickFormat? format) {
  final decimals = _decimalsToShow(ticks);
  return [
    for (final tick in ticks)
      TextPainter(
        text: TextSpan(
          text: format?.call(tick) ?? tick.toStringAsFixed(decimals),
          style: axisLabelStyle,
        ),
        textDirection: TextDirection.ltr,
      )..layout(),
  ];
}

void disposeLabels(List<TextPainter> labels) {
  for (final label in labels) {
    label.dispose();
  }
}

/// 0 for a step of 2, 1 for a step of 0.2, 2 for a step of 0.05.
int _decimalsToShow(List<double> ticks) {
  if (ticks.length < 2) return 0;
  final step = ticks[1] - ticks[0];
  return step >= 1 ? 0 : (-math.log(step) / math.ln10).ceil();
}
