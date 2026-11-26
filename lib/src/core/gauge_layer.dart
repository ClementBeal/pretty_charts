import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';

/// Writes a value of a [GaugeLayer]: the value itself, or one of the ends
/// of its range.
typedef GaugeLabelFormat = String Function(double value);

/// A part of the range of a [GaugeLayer] in a color of its own: the red
/// zone of a speedometer.
typedef GaugeBand = ({double from, double to, Color color});

/// A dial: an arc from [min] to [max], filled up to [value], or a needle
/// pointing at it, with the value written in its middle. How far a single
/// number is towards its goal, on a dashboard.
///
/// The arc goes along x around [sweep] of the turn, centered on 0, and along
/// y from 1 minus [thickness] to 1. It is drawn in a `Polar` with both
/// scales from 0 to 1:
///
/// ```dart
/// Chart(
///   coord: Polar(angle: LinearScale(0, 1), radius: LinearScale(0, 1)),
///   layers: [
///     GaugeLayer(key: 'speed', value: 72, max: 120, color: Colors.teal,
///         bands: [(from: 100, to: 120, color: Colors.red)], needle: true),
///   ],
/// )
/// ```
///
/// When the value changes, the arc grows or shrinks to it, the needle
/// turns. The pointer hits the arc filled up to the value, or the needle:
/// its [ChartHit] has the value as item.
final class GaugeLayer extends ChartLayer {
  const GaugeLayer({
    required super.key,
    required this.value,
    required this.color,
    this.min = 0,
    this.max = 100,
    this.bands = const [],
    this.needle = false,
    this.sweep = 0.75,
    this.thickness = 0.2,
    this.trackColor = const Color(0xFFE0E0E0),
    this.label = writeValue,
    this.labelColor = const Color(0xFF212121),
    this.labelFontSize = 28,
    this.rangeLabels = true,
  });

  final double value;

  /// Of the arc filled up to the value, or of the needle.
  final Color color;

  /// The value at the start of the arc.
  final double min;

  /// The value at the end of the arc.
  final double max;

  /// The parts of the range in colors of their own, over the arc. With
  /// bands, a needle shows the value best.
  final List<GaugeBand> bands;

  /// Whether a needle points at the value, instead of the arc being filled
  /// up to it.
  final bool needle;

  /// How much of the turn the arc goes around, between 0 and 1: 0.75 leaves
  /// a quarter of the circle open at the bottom, 0.5 makes a half circle.
  final double sweep;

  /// The thickness of the arc, as a share of the radius.
  final double thickness;

  /// Of the arc from [min] to [max], under the value and the bands.
  final Color trackColor;

  /// Writes the value in the middle of the dial, and, with [rangeLabels],
  /// [min] and [max] at the ends of the arc; nothing when null. By default,
  /// the value as it is, without trailing zeros.
  final GaugeLabelFormat? label;

  final Color labelColor;

  /// Of the value, in pixels; [min] and [max] are written smaller.
  final double labelFontSize;

  /// Whether [min] and [max] are written under the ends of the arc.
  final bool rangeLabels;

  /// What [label] writes by default: the value, with at most two decimals
  /// and without trailing zeros.
  static String writeValue(double value) {
    final text = value.toStringAsFixed(2);
    return text.contains('.') ? text.replaceFirst(RegExp(r'\.?0+$'), '') : text;
  }

  Object get trackKey => (key, #track);
  Object get bandsKey => (key, #bands);
  Object get hubKey => (key, #hub);
  Object get labelKey => (key, #label);
  Object get rangeLabelsKey => (key, #rangeLabels);

  /// The angle of [value] along x: from minus half the [sweep] at [min] to
  /// half of it at [max]. A value out of the range stops at its end.
  double angleOf(double value) {
    final share =
        max > min ? ((value - min) / (max - min)).clamp(0.0, 1.0) : 0.0;
    return sweep * (share - 0.5);
  }

  @override
  Object? itemOfMark(Object markKey, int index) =>
      markKey == key ? value : null;

  @override
  List<Mark> build() {
    final inner = 1 - thickness;
    final (start, end) = (-sweep / 2, sweep / 2);
    final angle = angleOf(value);
    return [
      RectsMark(
        key: trackKey,
        corners: Float64List.fromList([start, inner, end, 1]),
        color: trackColor,
      ),
      if (bands.isNotEmpty)
        RectsMark(
          key: bandsKey,
          corners: Float64List.fromList([
            for (final band in bands) ...[
              angleOf(band.from),
              inner,
              angleOf(band.to),
              1,
            ],
          ]),
          color: bands.first.color,
          colors: [for (final band in bands) band.color],
        ),
      if (needle) ...[
        // Along a radius, straight in a `Polar`.
        PathMark(
          key: key,
          points: Float64List.fromList([angle, 0, angle, 1 - thickness / 2]),
          color: color,
          strokeWidth: 4,
        ),
        PointsMark(
          key: hubKey,
          positions: Float64List.fromList([0, 0]),
          color: color,
          radius: 8,
        ),
      ] else
        RectsMark(
          key: key,
          corners: Float64List.fromList([start, inner, angle, 1]),
          color: color,
        ),
      if (label case final label?) ...[
        TextMark(
          key: labelKey,
          // Under the hub of the needle; else in the middle.
          positions: Float64List.fromList(needle ? [0.5, 0.4] : [0, 0]),
          texts: [label(value)],
          color: labelColor,
          fontSize: labelFontSize,
        ),
        if (rangeLabels)
          TextMark(
            key: rangeLabelsKey,
            positions: Float64List.fromList([
              start,
              inner + thickness / 2,
              end,
              inner + thickness / 2,
            ]),
            texts: [label(min), label(max)],
            color: labelColor,
            fontSize: labelFontSize / 2,
            offset: Offset(0, labelFontSize / 2 + 4),
          ),
      ],
    ];
  }
}
