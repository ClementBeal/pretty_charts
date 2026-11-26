import 'dart:typed_data';
import 'dart:ui';

import 'binning.dart';
import 'color_scale.dart';
import 'core.dart';
import 'time_scale.dart';

/// A day of a [CalendarHeatmapLayer], and its value: null on a day without
/// one.
typedef CalendarDay = ({DateTime date, double? value});

/// A value per day, as a calendar: a square per day, a column per week, from
/// Monday at the top to Sunday at the bottom, colored by its value. The
/// contributions of a GitHub profile, the steps walked each day.
///
/// The days come as two lists, or as [items] of any type. The values of
/// the same day add up; the days between without a value are in
/// [emptyColor].
///
/// Each week goes along x from its Monday to the next one, as dates on a
/// `TimeScale`, which writes the months along x. Each day goes along y at
/// the place of its name in [weekdays], which go from the bottom: a
/// `CategoryScale` of them writes the days along y.
///
/// ```dart
/// Chart(
///   coord: Cartesian(x: TimeScale.auto(),
///       y: CategoryScale(CalendarHeatmapLayer.weekdays)),
///   axes: [CartesianAxis.bottom(), CartesianAxis.left()],
///   layers: [
///     CalendarHeatmapLayer.from(commits, key: 'commits',
///         date: (commit) => commit.date, value: (commit) => 1),
///   ],
/// )
/// ```
///
/// The pointer hits a day: its [ChartHit] has its [CalendarDay] as item.
final class CalendarHeatmapLayer<T> extends ChartLayer {
  const CalendarHeatmapLayer({
    required super.key,
    required List<DateTime> dates,
    required List<double> values,
    this.colorScale = ColorScale.greens,
    this.colorRange,
    this.emptyColor = const Color(0xFFEBEDF0),
    this.borderColor = const Color(0xFFFFFFFF),
    this.borderWidth = 2,
    this.start,
    this.end,
    this.label,
  })  : items = null,
        _dates = dates,
        _values = values,
        _dateOf = null,
        _valueOf = null;

  const CalendarHeatmapLayer.from(
    List<T> this.items, {
    required super.key,
    required DateTime Function(T item) date,
    required num Function(T item) value,
    this.colorScale = ColorScale.greens,
    this.colorRange,
    this.emptyColor = const Color(0xFFEBEDF0),
    this.borderColor = const Color(0xFFFFFFFF),
    this.borderWidth = 2,
    this.start,
    this.end,
    this.label,
  })  : _dateOf = date,
        _valueOf = value,
        _dates = null,
        _values = null;

  /// The objects the values come from, or null when they come as lists.
  final List<T>? items;

  final List<DateTime>? _dates;
  final List<double>? _values;
  final DateTime Function(T item)? _dateOf;
  final num Function(T item)? _valueOf;

  /// The colors of the values, from the smallest to the largest.
  final ColorScale colorScale;

  /// The values the ends of [colorScale] stand for, or null for the
  /// smallest and the largest values of the days.
  final DataRange? colorRange;

  /// Of the days without a value.
  final Color emptyColor;

  /// The line between the days.
  final Color borderColor;

  /// In pixels. No line at 0.
  final double borderWidth;

  /// The first day of the calendar, or null for the first day with a value.
  final DateTime? start;

  /// The last day of the calendar, or null for the last day with a value.
  final DateTime? end;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// The names of the days of the week from the bottom, at their places
  /// along y: the categories of a `CategoryScale` that writes them. Names
  /// in another language go in the same order.
  static const weekdays = ['Sun', 'Sat', 'Fri', 'Thu', 'Wed', 'Tue', 'Mon'];

  int get _length => items?.length ?? _dates!.length;

  DateTime _dateAt(int index) => switch (items) {
        final items? => _dateOf!(items[index]),
        null => _dates![index],
      };

  double _valueAt(int index) => switch (items) {
        final items? => _valueOf!(items[index]).toDouble(),
        null => _values![index],
      };

  static DateTime _dayOf(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// Every day from [start] to [end], with the sum of its values.
  List<CalendarDay> get days {
    assert(
      items != null || _dates!.length == _values!.length,
      'dates and values must have the same length',
    );
    final sums = <DateTime, double>{};
    for (var i = 0; i < _length; i++) {
      final value = _valueAt(i);
      if (!value.isFinite) continue;
      sums.update(
        _dayOf(_dateAt(i)),
        (sum) => sum + value,
        ifAbsent: () => value,
      );
    }
    final dates = sums.keys.toList()..sort();
    final first = start != null ? _dayOf(start!) : dates.firstOrNull;
    final last = end != null ? _dayOf(end!) : dates.lastOrNull;
    if (first == null || last == null) return const [];
    return [
      // From one day to the next by the calendar, not by 24 hours, which a
      // change of the clock would make miss or repeat a day.
      for (var day = first;
          !day.isAfter(last);
          day = DateTime(day.year, day.month, day.day + 1))
        (date: day, value: sums[day]),
    ];
  }

  /// The smallest and the largest values of the days, or null when none
  /// has one.
  DataRange? get valueRange =>
      finiteRangeOf([for (final day in days) day.value ?? double.nan]);

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (
            label: label,
            symbol: LegendSymbol.box,
            color: colorScale.at(0.5),
          ),
        null => null,
      };

  @override
  CalendarDay? itemAt(int index) => days.elementAtOrNull(index);

  @override
  List<Mark> build() {
    final days = this.days;
    final range = colorRange ?? valueRange;
    final corners = Float64List(days.length * 4);
    for (final (i, (:date, value: _)) in days.indexed) {
      final monday =
          DateTime(date.year, date.month, date.day - date.weekday + 1);
      final row = (7 - date.weekday).toDouble();
      corners.setAll(i * 4, [
        TimeScale.valueOf(monday),
        row - 0.5,
        TimeScale.valueOf(DateTime(monday.year, monday.month, monday.day + 7)),
        row + 0.5,
      ]);
    }
    return [
      RectsMark(
        key: key,
        corners: corners,
        color: colorScale.at(0.5),
        colors: [
          for (final day in days)
            switch ((day.value, range)) {
              (final value?, final range?) =>
                colorScale.at(positionIn(range, value)),
              _ => emptyColor,
            },
        ],
        // A day moves to the same day, whatever comes in or leaves.
        itemKeys: [for (final day in days) day.date],
        borderColor: borderColor,
        borderWidth: borderWidth,
      ),
    ];
  }
}
