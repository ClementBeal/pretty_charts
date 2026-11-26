import 'package:flutter/foundation.dart' show listEquals;

import 'core.dart';

/// Names along an axis, each in a band of its own: the rows of a dot plot,
/// the countries of a bar chart.
///
/// The value of a category is its place in [categories], from 0: a layer
/// puts the items of a category at [valueOf] it. Each band is 1 wide, the
/// category in its middle, and the axis writes its name there.
///
/// ```dart
/// final schools = CategoryScale(['MIT', 'Yale', 'Harvard']);
/// Chart(
///   coord: Cartesian(x: LinearScale.auto(), y: schools),
///   axes: [CartesianAxis.left(grid: true)],
///   layers: [
///     ScatterLayer.from(salaries, key: 'women', x: (s) => s.women,
///         y: (s) => schools.valueOf(s.school), color: ...),
///   ],
/// )
/// ```
///
/// The same categories in another order, as when sorting the rows, are a
/// scale the chart moves to: each category slides to its new place with its
/// name, while the items, placed by [valueOf] in the new order, slide with
/// it.
final class CategoryScale implements Scale {
  CategoryScale(this.categories)
      : _places = null,
        start = -0.5,
        end = categories.length - 0.5;

  const CategoryScale._(this.categories, this._places, this.start, this.end);

  final List<String> categories;

  /// Where each category is, when not at its index: between two orders.
  final List<double>? _places;

  /// The value at the start of the axis, half a band before the first
  /// category; the end, half a band after the last one. Zooming and panning
  /// move them.
  final double start;
  final double end;

  /// The value of [category]: its place along the axis.
  double valueOf(String category) {
    final index = categories.indexOf(category);
    assert(index != -1, '$category is not one of $categories');
    return _placeAt(index);
  }

  double _placeAt(int index) => _places?[index] ?? index.toDouble();

  @override
  double normalize(double value) => (value - start) / (end - start);

  @override
  double denormalize(double position) => start + position * (end - start);

  /// Every category on screen, in their order along the axis, whatever
  /// [count]: where names would cover one another, the axis leaves some out.
  @override
  List<double> ticks(int count) {
    final (low, high) = start < end ? (start, end) : (end, start);
    return [
      for (var i = 0; i < categories.length; i++)
        if (_placeAt(i) case final place when place >= low && place <= high)
          place,
    ]..sort();
  }

  /// The name of the category at each tick.
  @override
  List<String> tickLabels(List<double> ticks) => [
        for (final tick in ticks) categories[_closestTo(tick)],
      ];

  int _closestTo(double value) {
    var closest = 0;
    for (var i = 1; i < categories.length; i++) {
      if ((_placeAt(i) - value).abs() < (_placeAt(closest) - value).abs()) {
        closest = i;
      }
    }
    return closest;
  }

  /// Between the same categories, in any order: each category moves from
  /// its place to its place in [other]. Between other categories, null: the
  /// change is immediate.
  @override
  CategoryScale? lerpTo(Scale other, double progress) {
    if (other is! CategoryScale ||
        other.categories.length != categories.length ||
        !other.categories.toSet().containsAll(categories)) {
      return null;
    }
    double lerp(double from, double to) => from + (to - from) * progress;
    return CategoryScale._(
      other.categories,
      [
        for (final (i, category) in other.categories.indexed)
          lerp(valueOf(category), other._placeAt(i)),
      ],
      lerp(start, other.start),
      lerp(end, other.end),
    );
  }

  /// Both ends get [factor] times closer to the focal value: the bands get
  /// wider, fewer of them on screen.
  @override
  CategoryScale zoomed(double focalPosition, double factor) {
    final focalValue = denormalize(focalPosition);
    return CategoryScale._(
      categories,
      _places,
      focalValue + (start - focalValue) / factor,
      focalValue + (end - focalValue) / factor,
    );
  }

  /// For the content to move forward, the ends move backward.
  @override
  CategoryScale panned(double distance) {
    final shift = distance * (end - start);
    return CategoryScale._(categories, _places, start - shift, end - shift);
  }

  /// The categories are given: the data does not change them.
  @override
  CategoryScale fitToData(DataRange? range) => this;

  @override
  bool operator ==(Object other) =>
      other is CategoryScale &&
      listEquals(other.categories, categories) &&
      listEquals(other._places, _places) &&
      other.start == start &&
      other.end == end;

  @override
  int get hashCode =>
      Object.hash(Object.hashAll(categories), start, end, _places == null);

  @override
  String toString() => 'CategoryScale($categories)';
}
