import 'dart:ui';

import 'core.dart';

/// A coord on its way from [from] to [to], when they cannot be interpolated
/// directly (a `Cartesian` becoming a `Polar`).
///
/// Each data point is projected by both coords, and drawn between the two
/// pixels: at [progress] 0 the chart looks like [from], at 1 like [to]. This is
/// what morphs a line chart into a radar, or bars into a pie.
final class BlendedCoord implements Coord {
  const BlendedCoord(this.from, this.to, this.progress);

  final Coord from;
  final Coord to;

  /// From 0 ([from]) to 1 ([to]).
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

/// The [C] that [coord] shows, and how visible it is: fully in a [C], partly
/// while morphing to or from one, not at all (null) in another coord.
///
/// What an axis made for one kind of coord uses to fade in and out:
/// `findCoord<Cartesian>(coord)` for a Cartesian axis.
({C coord, double opacity})? findCoord<C extends Coord>(Coord coord) {
  if (coord is C) return (coord: coord, opacity: 1);
  if (coord is! BlendedCoord) return null;
  final BlendedCoord(:from, :to, :progress) = coord;
  // Morphing between two [C], like a Cartesian reversing an axis: it stays.
  if (to is C) return (coord: to, opacity: from is C ? 1 : progress);
  if (from is C) return (coord: from, opacity: 1 - progress);
  return null;
}
