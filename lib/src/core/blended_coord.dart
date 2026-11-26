import 'dart:ui';

import 'core.dart';

/// A coord on its way from [from] to [to], when they cannot be interpolated
/// in a better way.
///
/// Each data point is projected by both coords, and drawn between the two
/// pixels: at [progress] 0 the chart looks like [from], at 1 like [to]. It
/// works for any two coords, but each point moves in a straight line: a
/// dedicated morph, like a `Cartesian` rolling into a `Polar`, looks better.
final class BlendedCoord implements CoordMorph {
  const BlendedCoord(this.from, this.to, this.progress);

  @override
  final Coord from;

  @override
  final Coord to;

  /// From 0 ([from]) to 1 ([to]).
  @override
  final double progress;

  @override
  Offset project(
    double firstAxisValue,
    double secondAxisValue,
    Rect plotArea,
  ) =>
      Offset.lerp(
        from.project(firstAxisValue, secondAxisValue, plotArea),
        to.project(firstAxisValue, secondAxisValue, plotArea),
        progress,
      )!;

  /// Segments follow the coords only if both keep them straight.
  @override
  bool get preservesStraightLines =>
      from.preservesStraightLines && to.preservesStraightLines;

  @override
  Coord? lerpTo(Coord other, double progress) => null;

  /// A gesture during a morph applies to where the morph goes.
  @override
  Coord zoomed(Offset focalPoint, double factor, Rect plotArea) =>
      to.zoomed(focalPoint, factor, plotArea);

  @override
  Coord panned(Offset delta, Rect plotArea) => to.panned(delta, plotArea);

  @override
  BlendedCoord fitToData(DataRange? firstAxis, DataRange? secondAxis) =>
      BlendedCoord(
        from.fitToData(firstAxis, secondAxis),
        to.fitToData(firstAxis, secondAxis),
        progress,
      );
}
