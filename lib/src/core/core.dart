import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/painting.dart' show EdgeInsets;

/// The smallest and largest values of the data along one axis.
typedef DataRange = ({double min, double max});

/// Converts a data value into a position between 0 and 1, and back.
///
/// Example: with a domain of 1990..2000, `normalize(1995)` returns 0.5.
abstract interface class Scale {
  double normalize(double value);
  double denormalize(double position);

  /// Round values to put ticks on, about [count] of them, in ascending order.
  ///
  /// Example: with a domain of 0..10 and a count of 5, returns
  /// `[0, 2, 4, 6, 8, 10]`.
  List<double> ticks(int count);

  /// The scale between this one (progress 0) and [other] (progress 1), or
  /// null when they cannot be interpolated: the change is then immediate.
  Scale? lerpTo(Scale other, double progress);

  /// This scale zoomed by [factor] (above 1 zooms in) around
  /// [focalPosition], a position between 0 and 1 that stays in place.
  Scale zoomed(double focalPosition, double factor);

  /// This scale moved so that the content moves by [distance], a fraction of
  /// the visible range (0.1 moves the content by a tenth of the axis).
  Scale panned(double distance);

  /// The scale to use for data spanning [range] (null when there is no
  /// data). A scale with a fixed domain returns itself; an automatic one
  /// returns a scale with a domain computed from [range].
  Scale fitToData(DataRange? range);
}

/// A coordinate system: owns its scales and converts a data point into a pixel
/// of [plotArea].
///
/// Each coordinate system has its own axes: `Cartesian(x:, y:)`,
/// `Polar(angle:, radius:)`, later `Ternary(a:, b:, c:)`…
///
/// Marks are never stored in pixels: this is the only place where pixels
/// appear. Resizing, zooming or switching to another coordinate system only
/// changes this step, not the marks.
abstract interface class Coord {
  /// [firstAxisValue] and [secondAxisValue] are data values along the axes of
  /// the coordinate system, in their declaration order: x and y for
  /// `Cartesian`, angle and radius for `Polar`.
  Offset project(double firstAxisValue, double secondAxisValue, Rect plotArea);

  /// The coord between this one (progress 0) and [other] (progress 1), or
  /// null when they cannot be interpolated (two different kinds of coord):
  /// the change is then immediate.
  Coord? lerpTo(Coord other, double progress);

  /// This coord zoomed by [factor] (above 1 zooms in) around [focalPoint], a
  /// pixel of [plotArea] that stays in place.
  Coord zoomed(Offset focalPoint, double factor, Rect plotArea);

  /// This coord moved so that the content follows a drag of [delta] pixels.
  Coord panned(Offset delta, Rect plotArea);

  /// This coord with its scales fitted to the data: [firstAxis] and
  /// [secondAxis] are the ranges of the data along its axes.
  Coord fitToData(DataRange? firstAxis, DataRange? secondAxis);

  /// Whether a straight segment between two data points stays straight on
  /// screen. When false, the chart cuts segments into small pieces so that
  /// they follow the coord: in polar, a straight line becomes a spiral.
  bool get preservesStraightLines;
}

/// A coord on its way from [from] (progress 0) to [to] (progress 1), drawn
/// during a transition between two coords.
///
/// Axes made for one kind of coord use it to fade in and out: see
/// [findCoord].
abstract interface class CoordMorph implements Coord {
  Coord get from;
  Coord get to;
  double get progress;
}

/// The [C] that [coord] shows, and how visible it is: fully in a [C], partly
/// while morphing to or from one, not at all (null) in another coord.
///
/// What an axis made for one kind of coord uses to fade in and out:
/// `findCoord<Cartesian>(coord)` for a Cartesian axis.
({C coord, double opacity})? findCoord<C extends Coord>(Coord coord) {
  if (coord is C) return (coord: coord, opacity: 1);
  if (coord is! CoordMorph) return null;
  final CoordMorph(:from, :to, :progress) = coord;
  // Morphing between two [C], like a Cartesian reversing an axis: it stays.
  if (to is C) return (coord: to, opacity: from is C ? 1 : progress);
  if (from is C) return (coord: from, opacity: 1 - progress);
  return null;
}

/// Something to draw, described as data. A mark does not draw itself: the
/// renderer does.
sealed class Mark {
  const Mark({required this.key});

  /// Identity of the mark across updates. Used later by animations: same key
  /// means same thing, so it moves instead of disappearing and reappearing.
  final Object key;
}

/// A line through points.
final class PathMark extends Mark {
  const PathMark({
    required super.key,
    required this.points,
    required this.color,
    this.strokeWidth = 2,
  });

  /// Data coordinates, interleaved: `x0, y0, x1, y1, …`.
  final Float64List points;

  final Color color;

  /// In pixels.
  final double strokeWidth;
}

/// A set of points.
final class PointsMark extends Mark {
  const PointsMark({
    required super.key,
    required this.positions,
    required this.color,
    this.radius = 4,
  });

  /// Data coordinates, interleaved: `x0, y0, x1, y1, …`.
  ///
  /// One object for all the points, not one per point, so a scatter of 100,000
  /// points stays a single typed array.
  final Float64List positions;

  final Color color;

  /// In pixels.
  final double radius;
}

/// Filled rectangles: bars.
///
/// Their edges go through the coord like lines do: in polar, a bar becomes a
/// slice.
final class RectsMark extends Mark {
  const RectsMark({
    required super.key,
    required this.corners,
    required this.color,
  });

  /// Two opposite corners per rectangle, in data coordinates, interleaved:
  /// `left0, bottom0, right0, top0, left1, bottom1, …`.
  ///
  /// Corners are points like any other: the chart fits its automatic scales
  /// and animates them the same way.
  final Float64List corners;

  final Color color;
}

/// Turns data into marks. A line chart and a scatter chart are two layers;
/// writing a new kind of chart means writing a new layer.
abstract class ChartLayer {
  const ChartLayer({required this.key});

  final Object key;

  List<Mark> build();
}

/// Explains the plot: a line, ticks and labels on one side, or a grid.
///
/// Axes are what decide the margins: the chart asks each axis how much room it
/// needs with [measure], and the plot area is what remains. They are painted
/// under the marks.
abstract class ChartAxis {
  const ChartAxis();

  /// Room needed around the plot area, in pixels.
  EdgeInsets measure(Coord coord);

  void paint(Canvas canvas, Coord coord, Rect plotArea);
}
