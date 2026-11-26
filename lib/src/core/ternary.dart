import 'dart:math' as math;
import 'dart:ui';

import 'core.dart';

/// A triangle for data made of three parts that add up to a [total]: the
/// share of clay, sand and silt in a soil, of three parties in the votes.
///
/// Each corner stands for one part: a point at a corner is made of that part
/// only, a point in the middle of the triangle of the three in equal shares.
/// Two parts are enough to place a point, the third being what remains, so a
/// layer gives them as x and y like in any other coord, x growing towards
/// the right and y upwards:
/// - the first value (x) is the part of the bottom right corner;
/// - the second value (y) is the part of the top corner;
/// - the bottom left corner gets the rest, [total] minus both.
///
/// ```dart
/// Chart(
///   coord: Ternary(total: 100),
///   axes: [TernaryAxis(top: 'Clay', left: 'Sand', right: 'Silt')],
///   layers: [
///     ScatterLayer.from(soils, key: 'soils', x: (s) => s.silt,
///         y: (s) => s.clay, color: ...),
///   ],
/// )
/// ```
///
/// Straight lines stay straight: the triangle is a `Cartesian` with the
/// same total on both axes, its top left corner slid to the middle. Morphing
/// between both slides every point sideways, the higher the further.
final class Ternary implements Coord {
  const Ternary({this.total = 1});

  /// What the three parts add up to: 1 for fractions, 100 for percentages.
  final double total;

  /// The triangle is the largest equilateral one, pointing up, that fits in
  /// [plotArea], centered in it.
  @override
  Offset project(double rightPart, double topPart, Rect plotArea) {
    final side = math.min(plotArea.width, plotArea.height / _heightPerSide);
    final height = side * _heightPerSide;
    final leftPart = total - rightPart - topPart;
    final center = plotArea.center;
    return Offset(
      // From the left corner to the right one as the right part grows over
      // the left one.
      center.dx + side / 2 * (rightPart - leftPart) / total,
      // From the bottom side to the top corner as the top part grows.
      center.dy + height / 2 - height * topPart / total,
    );
  }

  static final _heightPerSide = math.sqrt(3) / 2;

  @override
  bool get preservesStraightLines => true;

  /// Between two totals, the points slide from one to the other; towards
  /// another kind of coord, null: the chart blends them.
  @override
  Coord? lerpTo(Coord other, double progress) => switch (other) {
        Ternary(:final total) =>
          Ternary(total: lerpDouble(this.total, total, progress)!),
        _ => null,
      };

  /// Not supported yet: the chart stays as it is.
  @override
  Ternary zoomed(Offset focalPoint, double factor, Rect plotArea) => this;

  /// Not supported yet: the chart stays as it is.
  @override
  Ternary panned(Offset delta, Rect plotArea) => this;

  /// The triangle always shows every mix of the three parts, whatever the
  /// data.
  @override
  Ternary fitToData(DataRange? rightPart, DataRange? topPart) => this;

  @override
  bool operator ==(Object other) => other is Ternary && other.total == total;

  @override
  int get hashCode => total.hashCode;

  @override
  String toString() => 'Ternary(total: $total)';
}
