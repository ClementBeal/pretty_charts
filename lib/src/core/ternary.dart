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
///
/// Zooming in shows a smaller triangle, the mixes with at least [minRight]
/// of the right part, [minTop] of the top one and [minLeft] of the left one,
/// drawn as large as the whole one: the sides of a triangle keep the same
/// directions as it shrinks.
final class Ternary implements Coord {
  const Ternary({
    this.total = 1,
    this.minRight = 0,
    this.minTop = 0,
    this.minLeft = 0,
  });

  /// What the three parts add up to: 1 for fractions, 100 for percentages.
  final double total;

  /// The smallest share of each part the triangle shows: the share at the
  /// side facing its corner. All 0 by default, the whole triangle.
  final double minRight;
  final double minTop;
  final double minLeft;

  /// How much of each part the triangle shows, from its minimum at the side
  /// facing its corner to its maximum at the corner: the same for the three.
  double get span => total - minRight - minTop - minLeft;

  /// The triangle is the largest equilateral one, pointing up, that fits in
  /// [plotArea], centered in it.
  @override
  Offset project(double rightPart, double topPart, Rect plotArea) {
    final (:side, :height, :center) = _triangleIn(plotArea);
    // Shares of the triangle shown, from 0 at a side to 1 at its corner.
    final right = (rightPart - minRight) / span;
    final top = (topPart - minTop) / span;
    final left = (total - rightPart - topPart - minLeft) / span;
    return Offset(
      // From the left corner to the right one as the right part grows over
      // the left one.
      center.dx + side / 2 * (right - left),
      // From the bottom side to the top corner as the top part grows.
      center.dy + height / 2 - height * top,
    );
  }

  /// The data point at [pixel]: its right part and its top part. The
  /// inverse of [project].
  (double, double) unproject(Offset pixel, Rect plotArea) {
    final (:side, :height, :center) = _triangleIn(plotArea);
    final top = (center.dy + height / 2 - pixel.dy) / height;
    // right - left, and right + left = 1 - top.
    final right = ((pixel.dx - center.dx) / (side / 2) + 1 - top) / 2;
    return (minRight + right * span, minTop + top * span);
  }

  static ({double side, double height, Offset center}) _triangleIn(
    Rect plotArea,
  ) {
    final side = math.min(plotArea.width, plotArea.height / _heightPerSide);
    return (
      side: side,
      height: side * _heightPerSide,
      center: plotArea.center,
    );
  }

  static final _heightPerSide = math.sqrt(3) / 2;

  /// Zoomed in, the data beyond the triangle is left out; the whole
  /// triangle shows all of it, as points on its sides overflowing it.
  @override
  Path? clip(Rect plotArea) {
    if (span >= total) return null;
    final corners = [
      project(minRight, total - minRight - minLeft, plotArea),
      project(minRight, minTop, plotArea),
      project(total - minTop - minLeft, minTop, plotArea),
    ];
    return Path()..addPolygon(corners, true);
  }

  @override
  bool get preservesStraightLines => true;

  /// Between two totals or two views, the points slide from one to the
  /// other; towards another kind of coord, null: the chart blends them.
  @override
  Coord? lerpTo(Coord other, double progress) => switch (other) {
        Ternary() => Ternary(
            total: lerpDouble(total, other.total, progress)!,
            minRight: lerpDouble(minRight, other.minRight, progress)!,
            minTop: lerpDouble(minTop, other.minTop, progress)!,
            minLeft: lerpDouble(minLeft, other.minLeft, progress)!,
          ),
        _ => null,
      };

  /// A triangle [factor] times smaller (above 1 zooms in), the point under
  /// [focalPoint] staying in place: each minimum gets [factor] times closer
  /// to the share of its part there. It never shows more than the whole
  /// triangle.
  @override
  Ternary zoomed(Offset focalPoint, double factor, Rect plotArea) {
    final (right, top) = unproject(focalPoint, plotArea);
    final left = total - right - top;
    if (span / factor >= total) return Ternary(total: total);
    return _withMinimums(
      right - (right - minRight) / factor,
      top - (top - minTop) / factor,
      left - (left - minLeft) / factor,
    );
  }

  /// The triangle moved so that the content follows the drag, as far as the
  /// shares stay between 0 and the total.
  @override
  Ternary panned(Offset from, Offset to, Rect plotArea) {
    final (fromRight, fromTop) = unproject(from, plotArea);
    final (toRight, toTop) = unproject(to, plotArea);
    // For the content to move by the drag, the minimums move against it.
    final (right, top) = (toRight - fromRight, toTop - fromTop);
    return _withMinimums(
      minRight - right,
      minTop - top,
      minLeft + right + top,
    );
  }

  /// A triangle with these minimums, which add up to total - [span], none of
  /// them below 0: the triangle stops at the sides of the whole one.
  Ternary _withMinimums(double right, double top, double left) {
    final minimums = [right, top, left];
    final shortfall = minimums.fold(0.0, (sum, m) => sum + math.min(0, m));
    if (shortfall < 0) {
      // Taken from the other minimums, in proportion: they still add up to
      // the same.
      final positive = minimums.fold(0.0, (sum, m) => sum + math.max(0, m));
      final kept = (positive + shortfall) / positive;
      for (var i = 0; i < 3; i++) {
        minimums[i] = math.max(0.0, minimums[i]) * kept;
      }
    }
    return Ternary(
      total: total,
      minRight: minimums[0],
      minTop: minimums[1],
      minLeft: minimums[2],
    );
  }

  /// The triangle shows the same mixes whatever the data.
  @override
  Ternary fitToData(
    DataRange? rightPart,
    DataRange? topPart, [
    DataRange? _,
  ]) =>
      this;

  @override
  bool operator ==(Object other) =>
      other is Ternary &&
      other.total == total &&
      other.minRight == minRight &&
      other.minTop == minTop &&
      other.minLeft == minLeft;

  @override
  int get hashCode => Object.hash(total, minRight, minTop, minLeft);

  @override
  String toString() => 'Ternary(total: $total, minRight: $minRight, '
      'minTop: $minTop, minLeft: $minLeft)';
}
