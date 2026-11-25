import 'dart:math' as math;

import 'core.dart';

/// Maps [min]..[max] linearly onto 0..1.
///
/// Values outside the domain map outside 0..1 (a value below [min] gives a
/// negative position): clipping is done when drawing, not here.
final class LinearScale implements Scale {
  const LinearScale(this.min, this.max)
      : assert(min != max, 'A scale domain cannot be empty: min == max');

  final double min;
  final double max;

  @override
  double normalize(double value) => (value - min) / (max - min);

  @override
  double denormalize(double position) => min + position * (max - min);

  /// Interpolates both ends of the domain. Returns null when one scale is
  /// reversed and not the other: halfway, the domain would be empty.
  @override
  LinearScale? lerpTo(Scale other, double progress) {
    if (other is! LinearScale) return null;
    if ((max > min) != (other.max > other.min)) return null;
    return LinearScale(
      min + (other.min - min) * progress,
      max + (other.max - max) * progress,
    );
  }

  /// Both ends get [factor] times closer to the focal value.
  @override
  LinearScale zoomed(double focalPosition, double factor) {
    final focalValue = denormalize(focalPosition);
    return LinearScale(
      focalValue + (min - focalValue) / factor,
      focalValue + (max - focalValue) / factor,
    );
  }

  /// For the content to move forward, the domain moves backward.
  @override
  LinearScale panned(double distance) {
    final shift = distance * (max - min);
    return LinearScale(min - shift, max - shift);
  }

  @override
  bool operator ==(Object other) =>
      other is LinearScale && other.min == min && other.max == max;

  @override
  int get hashCode => Object.hash(min, max);

  @override
  String toString() => 'LinearScale($min, $max)';

  /// Ticks are spaced by 1, 2 or 5 times a power of ten, whichever gives the
  /// count closest to [count].
  @override
  List<double> ticks(int count) {
    assert(count > 0, 'count must be positive');
    final low = math.min(min, max);
    final high = math.max(min, max);

    // The step that would give exactly [count] ticks, e.g. 0.6 for -1.5..1.5.
    final roughStep = (high - low) / count;

    // Split it into a power of ten and a ratio between 1 and 10:
    // 0.6 = 0.1 × 6.
    final powerOfTen =
        math.pow(10, (math.log(roughStep) / math.ln10).floor()).toDouble();
    final ratio = roughStep / powerOfTen;

    // Round the ratio to the closest of 1, 2, 5 and 10. "Closest" is measured
    // as a factor, not a difference: 2 is as far from 1 as 10 is from 5 (×2).
    // So the boundary between two neighbours is their geometric mean, the
    // value that is the same factor away from both: √(1×2) ≈ 1.41,
    // √(2×5) ≈ 3.16 and √(5×10) ≈ 7.07. A ratio of 6 is above 3.16 and below
    // 7.07, so it becomes 5, and the step 0.1 × 5 = 0.5.
    final multiplier = ratio >= math.sqrt(5 * 10)
        ? 10
        : ratio >= math.sqrt(2 * 5)
            ? 5
            : ratio >= math.sqrt(1 * 2)
                ? 2
                : 1;
    final step = multiplier * powerOfTen;

    if (step >= 1) {
      return [
        for (var i = (low / step).ceil(); i <= (high / step).floor(); i++)
          i * step,
      ];
    }
    // Below 1, divide by the inverse of the step instead of multiplying by the
    // step: 3 / 5 gives 0.6, whereas 3 * 0.2 gives 0.6000000000000001.
    final stepsPerUnit = (1 / step).roundToDouble();
    return [
      for (var i = (low * stepsPerUnit).ceil();
          i <= (high * stepsPerUnit).floor();
          i++)
        i / stepsPerUnit,
    ];
  }
}
