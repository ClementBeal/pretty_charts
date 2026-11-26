import 'dart:math' as math;
import 'dart:ui';

import 'cartesian.dart';
import 'cartesian_polar_morph.dart';
import 'core.dart';

/// A circular coordinate system: the first axis goes around the circle, the
/// second one from the center to the edge.
///
/// The [angle] scale covers one full turn, clockwise from [startAngle] (the
/// top by default). The [radius] scale goes from the center (position 0) to
/// the edge of the largest circle that fits in the plot area (position 1).
///
/// ```dart
/// Chart(
///   coord: Polar(angle: LinearScale(0, 10), radius: LinearScale.auto()),
///   layers: [LineLayer(...)],
/// )
/// ```
///
/// A line chart drawn in polar becomes a radar; once bars exist, a stacked bar
/// becomes a pie.
final class Polar implements Coord {
  const Polar({
    required this.angle,
    required this.radius,
    this.startAngle = -math.pi / 2,
  });

  final Scale angle;
  final Scale radius;

  /// Where the angle scale starts, in radians from the right (0), clockwise
  /// on screen. -π/2 is the top.
  final double startAngle;

  @override
  Offset project(double angleValue, double radiusValue, Rect plotArea) =>
      plotArea.center +
      Offset.fromDirection(
        angleToRadians(angleValue),
        radiusToPixels(radiusValue, plotArea),
      );

  /// The direction of [angleValue] on screen. Screen y grows downwards, so a
  /// growing angle turns clockwise.
  double angleToRadians(double angleValue) =>
      startAngle + angle.normalize(angleValue) * 2 * math.pi;

  /// The distance of [radiusValue] from the center, in pixels.
  double radiusToPixels(double radiusValue, Rect plotArea) =>
      radius.normalize(radiusValue) * maxRadius(plotArea);

  /// The radius of the largest circle that fits in [plotArea].
  double maxRadius(Rect plotArea) => plotArea.shortestSide / 2;

  @override
  Path? clip(Rect plotArea) => null;

  @override
  bool get preservesStraightLines => false;

  @override
  Coord? lerpTo(Coord other, double progress) {
    if (other is Cartesian) {
      return CartesianPolarMorph(other, this, 1 - progress);
    }
    if (other is! Polar) return null;
    final angle = this.angle.lerpTo(other.angle, progress);
    final radius = this.radius.lerpTo(other.radius, progress);
    if (angle == null || radius == null) return null;
    return Polar(
      angle: angle,
      radius: radius,
      startAngle: lerpDouble(startAngle, other.startAngle, progress)!,
    );
  }

  /// Zooms along the radius around the circle through [focalPoint], which
  /// stays in place: the plot keeps its full turn, and the rings near the
  /// pointer spread out.
  @override
  Polar zoomed(Offset focalPoint, double factor, Rect plotArea) => Polar(
        angle: angle,
        radius: radius.zoomed(
          (focalPoint - plotArea.center).distance / maxRadius(plotArea),
          factor,
        ),
        startAngle: startAngle,
      );

  /// Turns the chart by the angle the drag goes around the center, and moves
  /// the rings by how much it goes away from it or towards it.
  @override
  Polar panned(Offset from, Offset to, Rect plotArea) {
    final center = plotArea.center;
    final (before, after) = (from - center, to - center);
    // A drag through the center turns by no angle at all.
    final turn = before.distance == 0 || after.distance == 0
        ? 0.0
        : _between(after.direction - before.direction);
    return Polar(
      angle: angle,
      radius: radius.panned(
        (after.distance - before.distance) / maxRadius(plotArea),
      ),
      startAngle: startAngle + turn,
    );
  }

  /// [angle] in radians, between -π and π: the shorter way round.
  static double _between(double angle) =>
      (angle + math.pi) % (2 * math.pi) - math.pi;

  @override
  Polar fitToData(
    DataRange? angleRange,
    DataRange? radiusRange, [
    DataRange? _,
  ]) =>
      Polar(
        angle: angle.fitToData(angleRange),
        radius: radius.fitToData(radiusRange),
        startAngle: startAngle,
      );

  @override
  bool operator ==(Object other) =>
      other is Polar &&
      other.angle == angle &&
      other.radius == radius &&
      other.startAngle == startAngle;

  @override
  int get hashCode => Object.hash(angle, radius, startAngle);

  @override
  String toString() =>
      'Polar(angle: $angle, radius: $radius, startAngle: $startAngle)';
}
