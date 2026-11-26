import 'dart:math' as math;
import 'dart:ui';

import 'cartesian.dart';
import 'core.dart';
import 'polar.dart';

/// A [Cartesian] rolling up into a [Polar]: the x axis bends into an arc that
/// closes into a circle, and the y axis becomes the radius.
///
/// At [progress] 0 it is exactly [cartesian], at 1 exactly [polar]. In
/// between, the plot is a ring sector covering `progress` of a turn: a band
/// whose inner edge is the x axis (y at its minimum) and whose outer edge is
/// the top of the plot. The inner edge shrinks from the width of the plot to
/// nothing, the center of the circle. The start of the x axis keeps pointing
/// to the same place, where the angle of [polar] starts, so the chart rolls up
/// without spinning.
///
/// [Cartesian.lerpTo] and [Polar.lerpTo] create it: a chart going from one to
/// the other uses it without anything to set up.
final class CartesianPolarMorph implements CoordMorph {
  CartesianPolarMorph(this.cartesian, this.polar, this.progress);

  final Cartesian cartesian;
  final Polar polar;

  /// From 0 ([cartesian]) to 1 ([polar]), whichever way the chart goes.
  @override
  final double progress;

  @override
  Cartesian get from => cartesian;

  @override
  Polar get to => polar;

  @override
  Offset project(
    double firstAxisValue,
    double secondAxisValue,
    Rect plotArea,
  ) {
    if (progress <= 0) {
      return cartesian.project(firstAxisValue, secondAxisValue, plotArea);
    }
    if (progress >= 1) {
      return polar.project(firstAxisValue, secondAxisValue, plotArea);
    }
    // Positions between 0 and 1 along the bent x axis and across the band.
    final along = lerpDouble(
      cartesian.x.normalize(firstAxisValue),
      polar.angle.normalize(firstAxisValue),
      progress,
    )!;
    final across = lerpDouble(
      cartesian.y.normalize(secondAxisValue),
      polar.radius.normalize(secondAxisValue),
      progress,
    )!;
    final ring = _ringIn(plotArea);
    return ring.center +
        Offset.fromDirection(
          ring.startAngle + along * ring.sweep,
          (ring.innerRadius + across) * ring.bandWidth,
        );
  }

  _Ring? _cachedRing;
  Rect? _cachedPlotArea;

  /// The ring sector for this progress, fitted to [plotArea]. Computed once
  /// per plot area: every projected point needs it.
  _Ring _ringIn(Rect plotArea) {
    if (plotArea == _cachedPlotArea) return _cachedRing!;
    _cachedPlotArea = plotArea;
    return _cachedRing = _smoothlyFitted(plotArea);
  }

  /// The ring sector for [progress], placed and sized like the average of
  /// the fitted ones a little before and after.
  ///
  /// The largest ring sector that fits changes its way of growing as the arc
  /// passes the right, the bottom or the left of the circle: the chart would
  /// suddenly speed up or slow down. Averaged over a stretch of progress, it
  /// changes pace smoothly.
  _Ring _smoothlyFitted(Rect plotArea) {
    // Narrower near the ends, which must be exactly the Cartesian and the
    // Polar.
    final halfWidth = math.min(
      _smoothing,
      math.min(progress, 1 - progress) / 2,
    );
    final ring = _fitted(progress, plotArea);
    if (halfWidth == 0) return ring;
    // Not the centers: far away at the start, they move too fast to be
    // averaged. The start of the x axis, in the bottom left corner at first,
    // moves calmly.
    var (axisStart, bandWidth, totalWeight) = (Offset.zero, 0.0, 0.0);
    // A triangle of weights, highest at progress.
    for (var sample = -_samples; sample <= _samples; sample++) {
      final weight = (_samples + 1 - sample.abs()).toDouble();
      final fitted =
          _fitted(progress + halfWidth * sample / _samples, plotArea);
      axisStart += fitted.axisStart * weight;
      bandWidth += fitted.bandWidth * weight;
      totalWeight += weight;
    }
    // The average may stick out of the plot by a few pixels: brought back in
    // by as little as that.
    return ring
        .movedTo(axisStart / totalWeight, bandWidth / totalWeight)
        .keptIn(plotArea);
  }

  /// How far before and after [progress] the fitted rings are averaged.
  static const _smoothing = 0.05;

  /// Fitted rings averaged on each side of [progress].
  static const _samples = 12;

  _Ring _fitted(double progress, Rect plotArea) => _Ring.fitted(
        sweep: progress * 2 * math.pi,
        // The inner edge, the x axis, is as long as the plot is wide at the
        // start, and shrinks to nothing: an arc of length (1 - progress) ×
        // width, in band widths (the height of the plot).
        innerArcLength: (1 - progress) * plotArea.width / plotArea.height,
        // Straight up at the start, like the y axis of the Cartesian.
        startAngle: lerpDouble(-math.pi / 2, polar.startAngle, progress)!,
        plotArea: plotArea,
      );

  @override
  Path? clip(Rect plotArea) => null;

  @override
  bool get preservesStraightLines => false;

  /// Keeps rolling from where it is, so that an interrupted transition goes
  /// back smoothly.
  @override
  Coord? lerpTo(Coord other, double progress) {
    // A Cartesian is this morph unrolled, a Polar this morph rolled up.
    final target = switch (other) {
      Cartesian() => CartesianPolarMorph(other, polar, 0),
      Polar() => CartesianPolarMorph(cartesian, other, 1),
      CartesianPolarMorph() => other,
      _ => null,
    };
    if (target == null) return null;
    final lerpedCartesian = cartesian.lerpTo(target.cartesian, progress);
    final lerpedPolar = polar.lerpTo(target.polar, progress);
    if (lerpedCartesian is! Cartesian || lerpedPolar is! Polar) return null;
    return CartesianPolarMorph(
      lerpedCartesian,
      lerpedPolar,
      lerpDouble(this.progress, target.progress, progress)!,
    );
  }

  /// A gesture applies to the coord the chart looks most like.
  @override
  Coord zoomed(Offset focalPoint, double factor, Rect plotArea) =>
      progress < 0.5
          ? cartesian.zoomed(focalPoint, factor, plotArea)
          : polar.zoomed(focalPoint, factor, plotArea);

  @override
  Coord panned(Offset from, Offset to, Rect plotArea) => progress < 0.5
      ? cartesian.panned(from, to, plotArea)
      : polar.panned(from, to, plotArea);

  @override
  CartesianPolarMorph fitToData(
    DataRange? firstAxis,
    DataRange? secondAxis, [
    DataRange? _,
  ]) =>
      CartesianPolarMorph(
        cartesian.fitToData(firstAxis, secondAxis),
        polar.fitToData(firstAxis, secondAxis),
        progress,
      );

  @override
  String toString() =>
      'CartesianPolarMorph($cartesian, $polar, progress: $progress)';
}

/// A ring sector on screen: what [CartesianPolarMorph] draws the plot in.
class _Ring {
  _Ring({
    required this.center,
    required this.startAngle,
    required this.sweep,
    required this.innerRadius,
    required this.bandWidth,
  });

  /// The largest ring sector with this shape that fits in [plotArea],
  /// centered in it.
  ///
  /// Its radii are measured in band widths: the outer radius is the inner
  /// one + 1.
  factory _Ring.fitted({
    required double sweep,
    required double innerArcLength,
    required double startAngle,
    required Rect plotArea,
  }) {
    final innerRadius = innerArcLength / sweep;
    final bounds = _bounds(innerRadius, innerRadius + 1, startAngle, sweep);
    final bandWidth = math.min(
      plotArea.width / bounds.width,
      plotArea.height / bounds.height,
    );
    return _Ring(
      center: plotArea.center - bounds.center * bandWidth,
      startAngle: startAngle,
      sweep: sweep,
      innerRadius: innerRadius,
      bandWidth: bandWidth,
    );
  }

  final Offset center;
  final double startAngle;

  /// Where the inner edge starts: the start of the x axis.
  Offset get axisStart =>
      center + Offset.fromDirection(startAngle, innerRadius * bandWidth);

  /// The same ring sector, [bandWidth] pixels wide, with the x axis starting
  /// at [axisStart].
  _Ring movedTo(Offset axisStart, double bandWidth) => _Ring(
        center: axisStart -
            Offset.fromDirection(startAngle, innerRadius * bandWidth),
        startAngle: startAngle,
        sweep: sweep,
        innerRadius: innerRadius,
        bandWidth: bandWidth,
      );

  /// The angle covered by the x axis, in radians.
  final double sweep;

  /// In band widths.
  final double innerRadius;

  /// In pixels.
  final double bandWidth;

  /// This ring sector, shrunk around the center of [plotArea] and moved as
  /// little as needed to be inside it.
  _Ring keptIn(Rect plotArea) {
    final unit = _bounds(innerRadius, innerRadius + 1, startAngle, sweep);
    final scale = math.min(
      1.0,
      math.min(
        plotArea.width / (unit.width * bandWidth),
        plotArea.height / (unit.height * bandWidth),
      ),
    );
    final scaledCenter = plotArea.center + (center - plotArea.center) * scale;
    final bounds = Rect.fromLTRB(
      scaledCenter.dx + unit.left * bandWidth * scale,
      scaledCenter.dy + unit.top * bandWidth * scale,
      scaledCenter.dx + unit.right * bandWidth * scale,
      scaledCenter.dy + unit.bottom * bandWidth * scale,
    );
    final shift = Offset(
      math.max(0, plotArea.left - bounds.left) -
          math.max(0, bounds.right - plotArea.right),
      math.max(0, plotArea.top - bounds.top) -
          math.max(0, bounds.bottom - plotArea.bottom),
    );
    return _Ring(
      center: scaledCenter + shift,
      startAngle: startAngle,
      sweep: sweep,
      innerRadius: innerRadius,
      bandWidth: bandWidth * scale,
    );
  }

  /// The bounding box of a ring sector centered on (0, 0).
  static Rect _bounds(
    double innerRadius,
    double outerRadius,
    double startAngle,
    double sweep,
  ) {
    final endAngle = startAngle + sweep;
    final extremes = [
      for (final angle in [startAngle, endAngle])
        for (final radius in [innerRadius, outerRadius])
          Offset.fromDirection(angle, radius),
      // Between its ends, the outer arc goes furthest right, down, left or up
      // where it crosses those directions: at multiples of a quarter turn.
      for (var quarter = (startAngle / (math.pi / 2)).ceil();
          quarter * math.pi / 2 <= endAngle;
          quarter++)
        Offset.fromDirection(quarter * math.pi / 2, outerRadius),
    ];
    return Rect.fromLTRB(
      extremes.map((point) => point.dx).reduce(math.min),
      extremes.map((point) => point.dy).reduce(math.min),
      extremes.map((point) => point.dx).reduce(math.max),
      extremes.map((point) => point.dy).reduce(math.max),
    );
  }
}
