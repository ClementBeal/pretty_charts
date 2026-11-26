import 'dart:math' as math;

import 'core.dart';
import 'linear_scale.dart';
import 'number_format.dart';

/// Maps [min]..[max] onto 0..1 so that each power of ten takes the same room:
/// 1, 10, 100 and 1000 are evenly spaced.
///
/// For data spanning several orders of magnitude, like concentrations or
/// frequencies. Values of 0 or below have no place on it: they are not drawn,
/// and a line breaks around them.
///
/// Use [LogScale.auto] to compute the domain from the data instead.
final class LogScale implements Scale {
  const LogScale(this.min, this.max)
      : assert(min > 0 && max > 0, 'A log scale only holds positive values'),
        assert(min != max, 'A scale domain cannot be empty: min == max');

  /// A log scale whose domain covers the data, rounded to powers of ten:
  /// data between 3 and 870 gives 1..1000.
  static AutoLogScale auto() => const AutoLogScale();

  final double min;
  final double max;

  @override
  double normalize(double value) =>
      (math.log(value) - math.log(min)) / (math.log(max) - math.log(min));

  @override
  double denormalize(double position) => math.exp(
        math.log(min) + position * (math.log(max) - math.log(min)),
      );

  /// Interpolates the ends of the domain in powers of ten, so that the axis
  /// moves evenly: halfway between 1..10 and 1..1000 is 1..100.
  @override
  LogScale? lerpTo(Scale other, double progress) {
    if (other is! LogScale) return null;
    if ((max > min) != (other.max > other.min)) return null;
    return LogScale(
      _lerpInLog(min, other.min, progress),
      _lerpInLog(max, other.max, progress),
    );
  }

  static double _lerpInLog(double from, double to, double progress) =>
      math.exp(math.log(from) + (math.log(to) - math.log(from)) * progress);

  /// The domain is zoomed in powers of ten, around the focal value.
  @override
  LogScale zoomed(double focalPosition, double factor) {
    final focalLog = math.log(denormalize(focalPosition));
    return LogScale(
      math.exp(focalLog + (math.log(min) - focalLog) / factor),
      math.exp(focalLog + (math.log(max) - focalLog) / factor),
    );
  }

  /// For the content to move forward, the domain moves backward, by a
  /// fraction of the powers of ten it covers.
  @override
  LogScale panned(double distance) {
    final ratio = math.pow(max / min, -distance).toDouble();
    return LogScale(min * ratio, max * ratio);
  }

  /// The domain is fixed: the data does not change it.
  @override
  LogScale fitToData(DataRange? range) => this;

  /// Depending on how many powers of ten the domain covers:
  /// - less than one: round values, like a linear scale (20, 40, 60);
  /// - a few: 1, 2 and 5 times each power of ten (10, 20, 50, 100);
  /// - many: powers of ten, every one or every few (1, 10, 100 or 1, 100,
  ///   10⁴).
  @override
  List<double> ticks(int count) {
    final low = math.min(min, max);
    final high = math.max(min, max);
    final decades = _log10(high / low);
    if (decades < 1) return LinearScale(low, high).ticks(count);

    final firstPower = _log10(low).floor();
    final lastPower = _log10(high).ceil();
    // 3 ticks per power of ten: 1, 2 and 5.
    if (decades * 3 <= count) {
      return [
        for (var power = firstPower; power <= lastPower; power++)
          for (final multiplier in const [1, 2, 5])
            if (_powerOfTen(power, times: multiplier) case final tick
                when tick >= low && tick <= high)
              tick,
      ];
    }
    final powersPerTick = math.max(1, (decades / count).ceil());
    return [
      for (var power = (firstPower / powersPerTick).ceil() * powersPerTick;
          power <= lastPower;
          power += powersPerTick)
        if (_powerOfTen(power) case final tick when tick >= low && tick <= high)
          tick,
    ];
  }

  /// Plain numbers from 0.001 to 9999, powers of ten beyond: `0.002`, `500`,
  /// `10⁶`, `2×10⁻⁵`.
  @override
  List<String> tickLabels(List<double> ticks) {
    // Below one power of ten, the ticks are linear ones.
    if (_log10(math.max(min, max) / math.min(min, max)) < 1) {
      return LinearScale(min, max).tickLabels(ticks);
    }
    return [for (final tick in ticks) _formatTick(tick)];
  }

  static String _formatTick(double tick) {
    final power = _log10(tick).floor();
    if (power >= -3 && power <= 3) {
      return tick.toStringAsFixed(math.max(0, -power));
    }
    return formatScientific(tick);
  }

  /// Rounded to cancel the errors of `log`: log10(1000) is 2.9999999999999996.
  static double _log10(double value) {
    final exact = math.log(value) / math.ln10;
    final rounded = exact.roundToDouble();
    return (exact - rounded).abs() < 1e-9 ? rounded : exact;
  }

  /// [times] × 10 to the [power]. Exact for negative powers too: 2 / 1000
  /// is 0.002, whereas 2 × math.pow(10, -3) is 0.0020000000000000005.
  static double _powerOfTen(int power, {int times = 1}) => power >= 0
      ? times * math.pow(10, power).toDouble()
      : times / math.pow(10, -power).toDouble();

  @override
  bool operator ==(Object other) =>
      other is LogScale && other.min == min && other.max == max;

  @override
  int get hashCode => Object.hash(LogScale, min, max);

  @override
  String toString() => 'LogScale($min, $max)';
}

/// A log scale whose domain is computed from the data: see [LogScale.auto].
final class AutoLogScale extends AutoScale {
  const AutoLogScale();

  /// The powers of ten around the positive data. Values of 0 or below cannot
  /// be shown: when the data has some, the domain starts 3 powers of ten
  /// below its largest value.
  @override
  LogScale fitToData(DataRange? range) {
    if (range == null || range.max <= 0) return const LogScale(1, 10);
    final high = range.max;
    final low = range.min > 0 ? range.min : high / 1000;
    final firstPower = LogScale._log10(low).floor();
    var lastPower = LogScale._log10(high).ceil();
    if (lastPower == firstPower) lastPower++;
    return LogScale(
      LogScale._powerOfTen(firstPower),
      LogScale._powerOfTen(lastPower),
    );
  }

  @override
  bool operator ==(Object other) => other is AutoLogScale;

  @override
  int get hashCode => (AutoLogScale).hashCode;

  @override
  String toString() => 'LogScale.auto()';
}
