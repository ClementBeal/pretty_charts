import 'core.dart';
import 'linear_scale.dart';

/// Maps dates from [start] to [end] onto 0..1, with ticks on round dates:
/// every 15 minutes, every day, every 3 months…
///
/// Marks hold numbers, so the data along this scale is in milliseconds since
/// the epoch: give the layer `TimeScale.valueOf(date)` for each date.
///
/// Use [TimeScale.auto] to compute the domain from the data instead.
final class TimeScale implements Scale {
  TimeScale(DateTime start, DateTime end)
      : this._(LinearScale(valueOf(start), valueOf(end)));

  const TimeScale._(this._linear);

  /// A time scale from the first to the last date of the data.
  static AutoTimeScale auto() => const AutoTimeScale();

  /// [date] as a value along a time scale.
  static double valueOf(DateTime date) =>
      date.millisecondsSinceEpoch.toDouble();

  /// The date of [value], in the local time zone.
  static DateTime dateOf(double value) =>
      DateTime.fromMillisecondsSinceEpoch(value.round());

  /// Dates are linear in time: the scale is a linear scale of milliseconds.
  final LinearScale _linear;

  DateTime get start => dateOf(_linear.min);
  DateTime get end => dateOf(_linear.max);

  @override
  double normalize(double value) => _linear.normalize(value);

  @override
  double denormalize(double position) => _linear.denormalize(position);

  @override
  TimeScale? lerpTo(Scale other, double progress) {
    if (other is! TimeScale) return null;
    final lerped = _linear.lerpTo(other._linear, progress);
    return lerped == null ? null : TimeScale._(lerped);
  }

  @override
  TimeScale zoomed(double focalPosition, double factor) =>
      TimeScale._(_linear.zoomed(focalPosition, factor));

  @override
  TimeScale panned(double distance) => TimeScale._(_linear.panned(distance));

  /// The domain is fixed: the data does not change it.
  @override
  TimeScale fitToData(DataRange? range) => this;

  /// Round dates, the closest interval to [count] ticks: 2 hours over a day,
  /// a month over a year.
  @override
  List<double> ticks(int count) {
    final low = start.isBefore(end) ? start : end;
    final high = start.isBefore(end) ? end : start;
    final interval = _TimeInterval.closestTo(high.difference(low) ~/ count);
    return [
      for (var date = interval.roundUp(low);
          !date.isAfter(high);
          date = interval.next(date))
        valueOf(date),
    ];
  }

  /// Each date written with the largest unit it starts: `2024` for the start
  /// of a year, `Mar` for the start of a month, `14 Mar` for the start of a
  /// day, `14:30` within a day.
  @override
  List<String> tickLabels(List<double> ticks) =>
      [for (final tick in ticks) _formatDate(dateOf(tick))];

  static String _formatDate(DateTime date) {
    String twoDigits(int number) => number.toString().padLeft(2, '0');
    final time = '${twoDigits(date.hour)}:${twoDigits(date.minute)}';
    if (date.second != 0) return '$time:${twoDigits(date.second)}';
    if (date.hour != 0 || date.minute != 0) return time;
    final month = _monthNames[date.month - 1];
    if (date.day != 1) return '${date.day} $month';
    if (date.month != 1) return month;
    return '${date.year}';
  }

  static const _monthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  bool operator ==(Object other) =>
      other is TimeScale && other._linear == _linear;

  @override
  int get hashCode => Object.hash(TimeScale, _linear);

  @override
  String toString() => 'TimeScale($start, $end)';
}

/// A time scale whose domain is computed from the data: see
/// [TimeScale.auto].
final class AutoTimeScale extends AutoScale {
  const AutoTimeScale();

  /// From the first to the last date. A single date gets an hour on each
  /// side; no data shows the first day of 1970.
  @override
  TimeScale fitToData(DataRange? range) {
    if (range == null) {
      return const TimeScale._(
          LinearScale(0, Duration.millisecondsPerDay * 1.0));
    }
    if (range.min == range.max) {
      const hour = Duration.millisecondsPerHour * 1.0;
      return TimeScale._(LinearScale(range.min - hour, range.max + hour));
    }
    return TimeScale._(LinearScale(range.min, range.max));
  }

  @override
  bool operator ==(Object other) => other is AutoTimeScale;

  @override
  int get hashCode => (AutoTimeScale).hashCode;

  @override
  String toString() => 'TimeScale.auto()';
}

enum _TimeUnit { second, minute, hour, day, week, month, year }

/// A round interval between two ticks, like 15 minutes or 3 months.
final class _TimeInterval {
  const _TimeInterval(this.unit, this.amount, this.approximateLength);

  /// Months and years have no fixed length: [approximateLength] is only used
  /// to pick an interval.
  factory _TimeInterval.closestTo(Duration length) {
    for (final interval in _intervals) {
      if (interval.approximateLength >= length) return interval;
    }
    // Over 10 years: a round number of years, like 20 or 50.
    final years = LinearScale.niceStep(0, length.inDays / 365, 1).ceil();
    return _TimeInterval(_TimeUnit.year, years, Duration(days: 365 * years));
  }

  static const _intervals = [
    _TimeInterval(_TimeUnit.second, 1, Duration(seconds: 1)),
    _TimeInterval(_TimeUnit.second, 5, Duration(seconds: 5)),
    _TimeInterval(_TimeUnit.second, 15, Duration(seconds: 15)),
    _TimeInterval(_TimeUnit.second, 30, Duration(seconds: 30)),
    _TimeInterval(_TimeUnit.minute, 1, Duration(minutes: 1)),
    _TimeInterval(_TimeUnit.minute, 5, Duration(minutes: 5)),
    _TimeInterval(_TimeUnit.minute, 15, Duration(minutes: 15)),
    _TimeInterval(_TimeUnit.minute, 30, Duration(minutes: 30)),
    _TimeInterval(_TimeUnit.hour, 1, Duration(hours: 1)),
    _TimeInterval(_TimeUnit.hour, 3, Duration(hours: 3)),
    _TimeInterval(_TimeUnit.hour, 6, Duration(hours: 6)),
    _TimeInterval(_TimeUnit.hour, 12, Duration(hours: 12)),
    _TimeInterval(_TimeUnit.day, 1, Duration(days: 1)),
    _TimeInterval(_TimeUnit.day, 2, Duration(days: 2)),
    _TimeInterval(_TimeUnit.week, 1, Duration(days: 7)),
    _TimeInterval(_TimeUnit.month, 1, Duration(days: 30)),
    _TimeInterval(_TimeUnit.month, 3, Duration(days: 91)),
    _TimeInterval(_TimeUnit.month, 6, Duration(days: 182)),
    _TimeInterval(_TimeUnit.year, 1, Duration(days: 365)),
    _TimeInterval(_TimeUnit.year, 2, Duration(days: 730)),
    _TimeInterval(_TimeUnit.year, 5, Duration(days: 1826)),
    _TimeInterval(_TimeUnit.year, 10, Duration(days: 3652)),
  ];

  final _TimeUnit unit;
  final int amount;
  final Duration approximateLength;

  /// The first tick at or after [date]: a multiple of [amount] of the unit,
  /// like 14:15 for 15 minutes, a Monday for a week, January, April, July or
  /// October for 3 months.
  DateTime roundUp(DateTime date) {
    final roundedDown = _roundDown(date);
    return roundedDown.isBefore(date) ? next(roundedDown) : roundedDown;
  }

  DateTime _roundDown(DateTime date) {
    final DateTime(:year, :month, :day, :hour, :minute, :second) = date;
    return switch (unit) {
      _TimeUnit.second =>
        DateTime(year, month, day, hour, minute, second - second % amount),
      _TimeUnit.minute =>
        DateTime(year, month, day, hour, minute - minute % amount),
      _TimeUnit.hour => DateTime(year, month, day, hour - hour % amount),
      // Days count from 1: with 2 days, the 1st, 3rd, 5th…
      _TimeUnit.day => DateTime(year, month, day - (day - 1) % amount),
      _TimeUnit.week => DateTime(year, month, day - (date.weekday - 1)),
      _TimeUnit.month => DateTime(year, month - (month - 1) % amount),
      _TimeUnit.year => DateTime(year - year % amount),
    };
  }

  /// Through the calendar rather than by adding a duration, so that ticks
  /// stay round across months of different lengths and daylight saving time.
  DateTime next(DateTime date) {
    final DateTime(:year, :month, :day, :hour, :minute, :second) = date;
    return switch (unit) {
      _TimeUnit.second =>
        DateTime(year, month, day, hour, minute, second + amount),
      _TimeUnit.minute => DateTime(year, month, day, hour, minute + amount),
      _TimeUnit.hour => DateTime(year, month, day, hour + amount),
      _TimeUnit.day => DateTime(year, month, day + amount),
      _TimeUnit.week => DateTime(year, month, day + 7 * amount),
      _TimeUnit.month => DateTime(year, month + amount),
      _TimeUnit.year => DateTime(year + amount),
    };
  }
}
