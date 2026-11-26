import 'dart:math' as math;

import 'core.dart';
import 'number_format.dart';

/// Maps [min]..[max] linearly onto 0..1.
///
/// Values outside the domain map outside 0..1 (a value below [min] gives a
/// negative position): clipping is done when drawing, not here.
///
/// Use [LinearScale.auto] to compute the domain from the data instead.
final class LinearScale implements Scale {
  const LinearScale(this.min, this.max)
      : assert(min != max, 'A scale domain cannot be empty: min == max');

  /// A linear scale whose domain covers the data, with a [margin] (a fraction
  /// of the data range) on both sides, rounded to round values.
  ///
  /// With data between -1 and 1 and the default margin, the domain is
  /// -1.5..1.5.
  ///
  /// With [includeZero], the domain also covers 0, with no margin beyond it:
  /// data between 4 and 26 gives 0..30. Use it when the distance to 0 means
  /// something, like the radius of a `Polar` or the height of a bar.
  static AutoLinearScale auto({
    double margin = 0.05,
    bool includeZero = false,
  }) =>
      AutoLinearScale(margin: margin, includeZero: includeZero);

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

  /// The domain is fixed: the data does not change it.
  @override
  LinearScale fitToData(DataRange? range) => this;

  @override
  bool operator ==(Object other) =>
      other is LinearScale && other.min == min && other.max == max;

  @override
  int get hashCode => Object.hash(min, max);

  @override
  String toString() => 'LinearScale($min, $max)';

  @override
  List<double> ticks(int count) {
    final low = math.min(min, max);
    final high = math.max(min, max);
    final step = niceStep(low, high, count);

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

  /// Just enough decimals to tell two consecutive ticks apart: 0 for a step
  /// of 2, 1 for a step of 0.2, 2 for a step of 0.05. Very large or very
  /// small values are written in scientific notation: `2×10⁸`, not
  /// `200000000`.
  @override
  List<String> tickLabels(List<double> ticks) {
    final largest = ticks.fold(0.0, (largest, tick) {
      return math.max(largest, tick.abs());
    });
    if (largest >= 1e6 || (largest > 0 && largest < 1e-3)) {
      return [for (final tick in ticks) formatScientific(tick)];
    }
    final step = ticks.length < 2 ? 1 : (ticks[1] - ticks[0]).abs();
    final decimals = step >= 1 ? 0 : (-math.log(step) / math.ln10).ceil();
    return [for (final tick in ticks) tick.toStringAsFixed(decimals)];
  }

  /// A round step (1, 2 or 5 times a power of ten) that cuts [low]..[high]
  /// into about [count] parts.
  static double niceStep(double low, double high, int count) {
    assert(count > 0, 'count must be positive');

    // The step that would give exactly [count] parts, e.g. 0.6 for -1.5..1.5.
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
    return multiplier * powerOfTen;
  }
}

/// A linear scale whose domain is computed from the data: see
/// [LinearScale.auto].
final class AutoLinearScale extends AutoScale {
  const AutoLinearScale({this.margin = 0.05, this.includeZero = false});

  /// Room added on both sides of the data, as a fraction of its range.
  final double margin;

  /// Whether the domain is stretched to cover 0.
  final bool includeZero;

  /// Rounded to the ticks the axis would show, so that the axis starts and
  /// ends on a labelled value.
  @override
  LinearScale fitToData(DataRange? range) {
    if (range == null) return const LinearScale(0, 1);

    var (low, high) = (range.min, range.max);
    if (low == high) {
      // A single value: center it in a range of its own size, or of 1 for 0.
      final halfRange = low == 0 ? 1.0 : low.abs() / 2;
      (low, high) = (low - halfRange, high + halfRange);
    }
    if (includeZero) (low, high) = (math.min(low, 0), math.max(high, 0));

    // No margin beyond 0 when it is included: 0..30 must not become -1.5..30.
    final padding = (high - low) * margin;
    if (!(includeZero && low == 0)) low -= padding;
    if (!(includeZero && high == 0)) high += padding;

    final step = LinearScale.niceStep(low, high, _tickCount);
    // Same precision trick as LinearScale.ticks: below 1, divide by the
    // inverse of the step rather than multiply by the step.
    if (step >= 1) {
      return LinearScale(
        (low / step).floorToDouble() * step,
        (high / step).ceilToDouble() * step,
      );
    }
    final stepsPerUnit = (1 / step).roundToDouble();
    return LinearScale(
      (low * stepsPerUnit).floorToDouble() / stepsPerUnit,
      (high * stepsPerUnit).ceilToDouble() / stepsPerUnit,
    );
  }

  /// The default tick count of the axes, so that the rounding matches them.
  static const _tickCount = 5;

  @override
  bool operator ==(Object other) =>
      other is AutoLinearScale &&
      other.margin == margin &&
      other.includeZero == includeZero;

  @override
  int get hashCode => Object.hash(margin, includeZero);

  @override
  String toString() =>
      'LinearScale.auto(margin: $margin, includeZero: $includeZero)';
}
