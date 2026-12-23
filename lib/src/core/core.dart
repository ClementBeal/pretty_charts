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

  /// What to write next to [ticks], which come from [ticks]: `0.5` for a
  /// linear scale, `10⁻³` for a logarithmic one, `Mar` or `14:00` for dates.
  List<String> tickLabels(List<double> ticks);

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

/// A scale whose domain is computed from the data, like `LinearScale.auto()`.
///
/// It is a placeholder: the chart replaces it with a real scale through
/// [fitToData] before using it, so it cannot convert values itself.
abstract class AutoScale implements Scale {
  const AutoScale();

  Never _notFitted() => throw StateError(
        'An automatic scale must be fitted to the data with fitToData before '
        'it is used',
      );

  @override
  double normalize(double value) => _notFitted();

  @override
  double denormalize(double position) => _notFitted();

  @override
  List<double> ticks(int count) => _notFitted();

  @override
  List<String> tickLabels(List<double> ticks) => _notFitted();

  @override
  Scale? lerpTo(Scale other, double progress) => _notFitted();

  @override
  Scale zoomed(double focalPosition, double factor) => _notFitted();

  @override
  Scale panned(double distance) => _notFitted();
}

/// A coordinate system: owns its scales and converts a data point into a pixel
/// of [plotArea].
///
/// Each coordinate system has its own axes: `Cartesian(x:, y:)`,
/// `Polar(angle:, radius:)`, `Ternary(total:)`…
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

  /// This coord moved so that the content follows a drag from the pixel
  /// [from] to the pixel [to]: what was under [from] is now under [to]. In a
  /// Cartesian only the difference counts; in a Polar, where the drag goes
  /// around the center turns the chart.
  Coord panned(Offset from, Offset to, Rect plotArea);

  /// This coord with its scales fitted to the data: [firstAxis],
  /// [secondAxis] and [thirdAxis] are the ranges of the data along its axes,
  /// in their declaration order. Only a coord with three axes, like
  /// `Cartesian3D`, has a third one: the others leave it out.
  Coord fitToData(
    DataRange? firstAxis,
    DataRange? secondAxis, [
    DataRange? thirdAxis,
  ]);

  /// Where the marks are drawn within [plotArea], or null for all of it:
  /// a zoomed in ternary shows the data inside its triangle only.
  Path? clip(Rect plotArea);

  /// Whether a straight segment between two data points stays straight on
  /// screen. When false, the chart cuts segments into small pieces so that
  /// they follow the coord: in polar, a straight line becomes a spiral.
  bool get preservesStraightLines;
}

/// A coordinate system with three axes, seen through a camera: a data point
/// has a depth as well as a pixel.
///
/// Marks with two values ([PathMark], [PointsMark]…) are drawn through
/// [project], on the floor of the space: a contour plot under a surface.
/// Marks with three values ([Mark3D]) are drawn through [project3D], the
/// farthest first, so that the nearest hide them.
abstract interface class Coord3D implements Coord {
  /// Where the data point ([firstAxisValue], [secondAxisValue],
  /// [thirdAxisValue]) is seen in [plotArea], and its depth: how far it is
  /// from the camera, in pixels, from any origin. What has a greater depth
  /// is behind.
  ({Offset pixel, double depth}) project3D(
    double firstAxisValue,
    double secondAxisValue,
    double thirdAxisValue,
    Rect plotArea,
  );

  /// Where the wall of the space behind the data is along the axis [axis]
  /// (0, 1 or 2, in the declaration order of the axes), as the camera sees
  /// it: the start of the axis or its end. Seen from above, the floor.
  double wallBehind(int axis);
}

/// A coord on its way from [from] (progress 0) to [to] (progress 1), drawn
/// during a transition between two coords.
///
/// Axes made for one kind of coord draw through it, so that they bend with
/// the marks, and fade in and out: see [findCoords].
abstract interface class CoordMorph implements Coord {
  Coord get from;
  Coord get to;
  double get progress;
}

/// The [C]s that [coord] shows, each with how visible it is: one, fully, in
/// a [C]; while morphing, the one fading out and the one fading in, among
/// those that are [C]s; none in another coord. A morph interrupted by another
/// one shows the [C]s of both, each once.
///
/// What an axis made for one kind of coord uses to fade in and out:
/// `findCoords<Cartesian>(coord)` for a Cartesian axis. It reads its ticks
/// from the [C] it is given, and draws them through [coord] so that they move
/// with the data.
List<({C coord, double opacity})> findCoords<C extends Coord>(Coord coord) {
  if (coord is C) return [(coord: coord, opacity: 1)];
  if (coord is! CoordMorph) return const [];
  final CoordMorph(:from, :to, :progress) = coord;
  final found = <({C coord, double opacity})>[];
  for (final (part, weight) in [(from, 1 - progress), (to, progress)]) {
    for (final (coord: shown, :opacity) in findCoords<C>(part)) {
      final same = found.indexWhere((found) => found.coord == shown);
      if (same == -1) {
        found.add((coord: shown, opacity: opacity * weight));
      } else {
        found[same] =
            (coord: shown, opacity: found[same].opacity + opacity * weight);
      }
    }
  }
  return found;
}

/// Something to draw, described as data. A mark does not draw itself: the
/// renderer does.
sealed class Mark {
  const Mark({required this.key});

  /// Identity of the mark across updates. Used later by animations: same key
  /// means same thing, so it moves instead of disappearing and reappearing.
  final Object key;
}

/// How a point is drawn.
enum PointShape {
  /// A filled disc.
  circle,

  /// A plus sign, as wide as the disc would be.
  cross,

  /// The outline of a square, as wide as the disc would be.
  square,

  /// A filled diamond, as wide as the disc would be.
  diamond,
}

/// A line through points.
final class PathMark extends Mark {
  const PathMark({
    required super.key,
    required this.points,
    required this.color,
    this.strokeWidth = 2,
    this.dash,
  });

  /// Data coordinates, interleaved: `x0, y0, x1, y1, …`.
  final Float64List points;

  final Color color;

  /// In pixels.
  final double strokeWidth;

  /// Lengths in pixels of the dashes and of the gaps after them, in turn:
  /// `[6, 4]` draws 6 pixels, leaves 4, and starts again. A solid line when
  /// null.
  final List<double>? dash;
}

/// A set of points.
final class PointsMark extends Mark {
  const PointsMark({
    required super.key,
    required this.positions,
    required this.color,
    this.radius = 4,
    this.radii,
    this.shape = PointShape.circle,
  });

  /// Data coordinates, interleaved: `x0, y0, x1, y1, …`.
  ///
  /// One object for all the points, not one per point, so a scatter of 100,000
  /// points stays a single typed array.
  final Float64List positions;

  final Color color;

  /// In pixels, for every point when [radii] is null.
  final double radius;

  /// One radius per point, in pixels, or null when they all have [radius]:
  /// bubbles.
  final Float64List? radii;

  /// Bubbles ([radii]) are always discs.
  final PointShape shape;

  double radiusAt(int index) => radii?[index] ?? radius;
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
    this.colors,
    this.itemKeys,
    this.pulls,
    this.borderColor = const Color(0x00000000),
    this.borderWidth = 0,
  });

  /// Two opposite corners per rectangle, in data coordinates, interleaved:
  /// `left0, bottom0, right0, top0, left1, bottom1, …`.
  ///
  /// Corners are points like any other: the chart fits its automatic scales
  /// and animates them the same way.
  final Float64List corners;

  /// The color of every rectangle when [colors] is null, and of the mark as
  /// a whole: what tells marks of the same series apart from the others.
  final Color color;

  /// One color per rectangle, or null when they all have [color]: the
  /// slices of a pie.
  final List<Color>? colors;

  /// One key per rectangle, or null. With keys, a transition moves each
  /// rectangle to the one with the same key, whatever their order and
  /// number: a slice that comes in grows from nothing between its
  /// neighbors, along x, one that leaves shrinks there.
  final List<Object>? itemKeys;

  /// One distance per rectangle, in pixels, that moves it away from its
  /// bottom side, in the direction it stands through the coord, or null
  /// when none moves: a slice pulled out of its pie along its middle, a
  /// part lifted out of a stacked bar.
  final Float64List? pulls;

  /// The line around each rectangle, [borderWidth] pixels wide, drawn over
  /// all of them: between rectangles side by side, as the tiles of a
  /// treemap, it separates them.
  final Color borderColor;

  /// In pixels. No border at 0.
  final double borderWidth;

  Color colorAt(int index) => colors?[index] ?? color;

  double pullAt(int index) => pulls?[index] ?? 0;
}

/// Filled shapes with a round outline: what marks of different kinds morph
/// through, so that a line can turn into bars, or points into a line. Also
/// the polygons of a `PolygonLayer`.
///
/// Any mark can be drawn as shapes. A line is a shape with no area and an
/// outline as wide as the line; a point, a shape shrunk to that point with an
/// outline as wide as the point; a bar, a filled shape without outline.
/// Between two of them, the corners of the shapes move, and the outline
/// thickens or thins: nothing fades.
final class ShapesMark extends Mark {
  const ShapesMark({
    required super.key,
    required this.shapes,
    required this.color,
    required this.strokeWidths,
    this.colors,
  });

  /// Each shape as the data points around it, interleaved: `x0, y0, x1, y1,
  /// …`. The first half of them goes along its top, from left to right, the
  /// second half along its bottom, back from right to left.
  final List<Float64List> shapes;

  final Color color;

  /// The outline of each shape, in pixels: none on a bar, the width of a
  /// line, the diameter of a point. One per shape, so that bubbles keep their
  /// sizes.
  final Float64List strokeWidths;

  /// One color per shape, or null when they all have [color]: the slices of
  /// a pie keep theirs while morphing.
  final List<Color>? colors;

  Color colorAt(int index) => colors?[index] ?? color;
}

/// Words written at data points: names of regions, values of slices.
///
/// A text is not data: it does not change the automatic scales, and the
/// pointer does not hit it. It never morphs into another kind of mark: a
/// text appearing grows from nothing, one leaving shrinks to nothing.
final class TextMark extends Mark {
  const TextMark({
    required super.key,
    required this.positions,
    required this.texts,
    required this.color,
    this.fontSize = 12,
    this.fontSizes,
    this.offset = Offset.zero,
    this.itemKeys,
    this.bounds,
    this.outward = false,
    this.anchor = TextAnchor.center,
    this.keepAll = false,
  });

  /// Where each text is centered, in data coordinates, interleaved: `x0, y0,
  /// x1, y1, …`; or, when [outward], where it starts.
  final Float64List positions;

  /// One per position.
  final List<String> texts;

  final Color color;

  /// In pixels, for every text when [fontSizes] is null.
  final double fontSize;

  /// One size per text, in pixels, or null when they all have [fontSize]:
  /// texts growing or shrinking during a transition.
  final Float64List? fontSizes;

  /// Moves every text by this many pixels from its position: `Offset(0,
  /// -12)` writes it above a point.
  final Offset offset;

  /// One key per text, or null. With keys, a transition moves each text to
  /// the one with the same key; without, to the same words, else in order.
  final List<Object>? itemKeys;

  /// One rectangle per text, as two opposite corners in data coordinates
  /// like those of a [RectsMark], or null. A text with a rectangle is
  /// written only where it fits inside it, drawn through the coord: the
  /// share of a slice too thin for it is left out.
  final Float64List? bounds;

  /// Whether each text is written just beyond its position, on the side
  /// where y grows through the coord, instead of centered on it: around a
  /// circle in a `Polar`, outside it, whatever its side; above its position
  /// in a `Cartesian`.
  final bool outward;

  /// Where each text stands along x from its position, unless [outward]:
  /// centered on it, or just after it or before it, as the names of the
  /// nodes beside them.
  final TextAnchor anchor;

  /// Whether to paint every text, even where it covers another one. By
  /// default, the later ones are left out.
  final bool keepAll;

  double fontSizeAt(int index) => fontSizes?[index] ?? fontSize;
}

/// Where a text of a [TextMark] stands along x from its position.
enum TextAnchor {
  /// Centered on it.
  center,

  /// Starting just after it, on its right.
  start,

  /// Ending just before it, on its left.
  end,
}

/// A value at each point of a grid, drawn as regions between [levels],
/// filled with colors, and lines along them: hills and valleys.
///
/// The regions and the lines are not stored: they are worked out from the
/// values when the mark is drawn. A transition between two marks of the same
/// grid and as many levels moves the values, and the regions and lines
/// follow, as hills growing; between others, one fades out as the other
/// fades in. It never morphs into another kind of mark.
final class ContourMark extends Mark {
  const ContourMark({
    required super.key,
    required this.values,
    required this.columns,
    required this.x,
    required this.y,
    required this.levels,
    this.bandColors,
    this.lineColors,
    this.lineWidth = 1,
    this.opacity = 1,
  });

  /// Row by row, [columns] values each, from the bottom row. NaN where there
  /// is no value: the cells around it are left empty.
  final Float64List values;

  final int columns;

  int get rows => columns == 0 ? 0 : values.length ~/ columns;

  /// The range the grid covers along x, from its first column to its last.
  final DataRange x;

  /// The range the grid covers along y, from its first row to its last.
  final DataRange y;

  /// Where the regions meet and the lines go, in ascending order.
  final List<double> levels;

  /// The color of each region, from below the lowest level to above the
  /// highest: one more than [levels]. Null when they are not filled.
  final List<Color>? bandColors;

  /// The color of the line of each level, or null for no lines.
  final List<Color>? lineColors;

  /// In pixels.
  final double lineWidth;

  /// How much the mark shows, while it fades in or out: not at all at 0,
  /// fully from 1 on. A transition from 2 to 0 waits for half its time
  /// before fading out.
  final double opacity;
}

/// A mark with three values per point, x, y and z, for a [Coord3D].
///
/// The chart draws the items of all of them together, the farthest first,
/// over the marks with two values: a point behind a surface is hidden by it,
/// one in front of it hides it. In a coord with two axes, z is left out: the
/// space is seen from above, as a plot of x and y.
///
/// A 3D mark never turns into a mark of another kind: it moves to a mark of
/// the same kind with as many items and the same key, else fades out as the
/// new one fades in.
sealed class Mark3D extends Mark {
  const Mark3D({required super.key, this.opacity = 1});

  /// How much the mark shows, while it fades in or out: not at all at 0,
  /// fully at 1.
  final double opacity;

  /// This mark showing as much as [opacity].
  Mark3D withOpacity(double opacity);
}

/// Points in space: a 3D scatter.
final class Points3DMark extends Mark3D {
  const Points3DMark({
    required super.key,
    required this.positions,
    required this.color,
    this.colors,
    this.radius = 4,
    this.shadows = false,
    super.opacity,
  });

  /// Data coordinates, interleaved: `x0, y0, z0, x1, y1, z1, …`.
  final Float64List positions;

  /// The color of every point when [colors] is null.
  final Color color;

  /// One color per point, or null when they all have [color].
  final List<Color>? colors;

  /// In pixels, whatever the depth.
  final double radius;

  /// Whether each point casts a shadow on the walls behind the data, in a
  /// [Coord3D]: where it is along the two other axes, seen on each wall.
  final bool shadows;

  int get length => positions.length ~/ 3;

  Color colorAt(int index) => colors?[index] ?? color;

  @override
  Points3DMark withOpacity(double opacity) => Points3DMark(
        key: key,
        positions: positions,
        color: color,
        colors: colors,
        radius: radius,
        shadows: shadows,
        opacity: opacity,
      );
}

/// A line through points in space.
final class Path3DMark extends Mark3D {
  const Path3DMark({
    required super.key,
    required this.points,
    required this.color,
    this.strokeWidth = 2,
    this.shadows = false,
    super.opacity,
  });

  /// Data coordinates, interleaved: `x0, y0, z0, x1, y1, z1, …`. NaN
  /// breaks the line.
  final Float64List points;

  final Color color;

  /// In pixels.
  final double strokeWidth;

  /// Whether the line casts a shadow on the walls behind the data, in a
  /// [Coord3D], like [Points3DMark.shadows].
  final bool shadows;

  int get length => points.length ~/ 3;

  @override
  Path3DMark withOpacity(double opacity) => Path3DMark(
        key: key,
        points: points,
        color: color,
        strokeWidth: strokeWidth,
        shadows: shadows,
        opacity: opacity,
      );
}

/// A height at each point of a grid, as a surface over x and y: hills and
/// valleys in space, lit from the upper left so that slopes show.
///
/// Seen from above, in a coord with two axes, it is a map of its colors: a
/// heatmap.
final class SurfaceMark extends Mark3D {
  const SurfaceMark({
    required super.key,
    required this.values,
    required this.columns,
    required this.x,
    required this.y,
    this.xs,
    this.ys,
    required this.colors,
    this.meshColor,
    this.meshWidth = 0.5,
    this.levels = const [],
    this.levelColor = const Color(0x99FFFFFF),
    this.levelWidth = 1,
    super.opacity,
  });

  /// The z of each point, row by row, [columns] values each, from the
  /// bottom row. NaN where there is no value: the cells around it are left
  /// out.
  final Float64List values;

  final int columns;

  int get rows => columns == 0 ? 0 : values.length ~/ columns;

  /// The range the grid covers along x, from its first column to its last.
  final DataRange x;

  /// The range the grid covers along y, from its first row to its last.
  final DataRange y;

  /// The x of each point, in the order of [values], or null when the columns
  /// are evenly spread over [x].
  final Float64List? xs;

  /// The y of each point, in the order of [values], or null when the rows
  /// are evenly spread over [y].
  final Float64List? ys;

  /// The color of each point, in the order of [values]. Between them, the
  /// colors blend.
  final List<Color> colors;

  /// The color of the lines along the rows and columns of the grid, or null
  /// for none.
  final Color? meshColor;

  /// In pixels.
  final double meshWidth;

  /// The heights to draw a line at on the surface, where it crosses them:
  /// its contours, as on a map of altitudes.
  final List<double> levels;

  /// The color of the lines of [levels].
  final Color levelColor;

  /// In pixels.
  final double levelWidth;

  /// The x of the point [index].
  double xAt(int index) =>
      xs?[index] ??
      (columns < 2
          ? x.min
          : x.min + (x.max - x.min) * (index % columns) / (columns - 1));

  /// The y of the point [index].
  double yAt(int index) =>
      ys?[index] ??
      (rows < 2
          ? y.min
          : y.min + (y.max - y.min) * (index ~/ columns) / (rows - 1));

  @override
  SurfaceMark withOpacity(double opacity) => SurfaceMark(
        key: key,
        values: values,
        columns: columns,
        x: x,
        y: y,
        xs: xs,
        ys: ys,
        colors: colors,
        meshColor: meshColor,
        meshWidth: meshWidth,
        levels: levels,
        levelColor: levelColor,
        levelWidth: levelWidth,
        opacity: opacity,
      );
}

/// The color of the item [index] of [mark]: the bar or the shape of that
/// index when they each have their own, the region of that index of a
/// [ContourMark], else the color of [mark].
Color colorOfItem(Mark mark, int index) => switch (mark) {
      RectsMark() => mark.colorAt(index),
      ShapesMark() => mark.colorAt(index),
      ContourMark(:final bandColors?) when index < bandColors.length =>
        bandColors[index],
      Points3DMark() when index < mark.length => mark.colorAt(index),
      SurfaceMark(:final colors) when index < colors.length => colors[index],
      _ => colorOf(mark),
    };

/// The color [mark] is drawn in, or the one that stands for it when its
/// items each have their own.
Color colorOf(Mark mark) => switch (mark) {
      PathMark(:final color) ||
      PointsMark(:final color) ||
      RectsMark(:final color) ||
      ShapesMark(:final color) ||
      TextMark(:final color) ||
      Points3DMark(:final color) ||
      Path3DMark(:final color) =>
        color,
      SurfaceMark(:final colors) =>
        colors.isEmpty ? const Color(0x00000000) : colors[colors.length ~/ 2],
      ContourMark(:final bandColors, :final lineColors) =>
        bandColors?.firstOrNull ??
            lineColors?.firstOrNull ??
            const Color(0x00000000),
    };

/// A data item under the pointer: a point of a line or of a scatter, a bar,
/// a polygon, or a point of a surface.
final class ChartHit {
  const ChartHit({
    required this.mark,
    required this.index,
    required this.x,
    required this.y,
    this.z,
    this.item,
  });

  /// The mark the item belongs to.
  final Mark mark;

  /// The key of the layer the item comes from.
  Object get layerKey => mark.key;

  /// The position of the item in its layer: the index of the point in `x`
  /// and `y`, or of the bar; 0 for a polygon; for a surface, the index of
  /// the point of its grid, row by row from the bottom.
  final int index;

  /// The data values of the point, of the middle of the top of the bar, or
  /// of the middle of the polygon.
  /// A date is in milliseconds: `TimeScale.dateOf(hit.x)` gives it back.
  final double x;
  final double y;

  /// The z of the point, for an item of a [Mark3D]; null for the others.
  final double? z;

  /// The object the item comes from, when its layer keeps it: with
  /// `LineLayer.from(measures, …)`, the measure.
  final Object? item;

  Color get color => colorOfItem(mark, index);

  @override
  bool operator ==(Object other) =>
      other is ChartHit &&
      identical(other.mark, mark) &&
      other.index == index &&
      other.x == x &&
      other.y == y &&
      other.z == z;

  @override
  int get hashCode => Object.hash(identityHashCode(mark), index, x, y, z);

  @override
  String toString() => 'ChartHit(${mark.key}, #$index, x: $x, y: $y'
      '${z == null ? '' : ', z: $z'})';
}

/// Turns data into marks. A line chart and a scatter chart are two layers;
/// writing a new kind of chart means writing a new layer.
abstract class ChartLayer {
  const ChartLayer({required this.key});

  /// Also the key of the marks it builds, which is how a tooltip tells which
  /// layer the data under the pointer comes from.
  final Object key;

  List<Mark> build();

  /// How the layer appears in a `ChartLegend`, or null to leave it out.
  LegendEntry? get legendEntry => null;

  /// Its lines in a `ChartLegend`: its [legendEntry], or one per item for a
  /// layer whose items each have a color, like the slices of a pie.
  List<LegendEntry> get legendEntries => [
        if (legendEntry case final entry?) entry,
      ];

  /// The data item behind the item [index] of the marks it builds: the
  /// object a point or a bar comes from, given back to a tooltip. Null when
  /// the layer does not keep it.
  Object? itemAt(int index) => null;

  /// The data item behind the item [index] of its mark of key [markKey], or
  /// null when the mark is not one of its own: [itemAt] for its mark of key
  /// [key]. A layer that builds several marks the pointer hits gives the
  /// items of the others.
  Object? itemOfMark(Object markKey, int index) =>
      markKey == key ? itemAt(index) : null;
}

/// A line in a `ChartLegend`: a small [symbol] in [color], then [label].
typedef LegendEntry = ({String label, LegendSymbol symbol, Color color});

enum LegendSymbol { line, point, box }

/// Explains the plot: a line, ticks and labels on one side, or a grid.
///
/// Axes are what decide the margins: the chart asks each axis how much room it
/// needs with [measure], and the plot area is what remains. They are painted
/// under the marks, except what [paintOver] paints.
abstract class ChartAxis {
  const ChartAxis();

  /// Room needed around the plot area, in pixels.
  EdgeInsets measure(Coord coord);

  void paint(Canvas canvas, Coord coord, Rect plotArea);

  /// Paints over the marks what they must not cover, like the outline of a
  /// plot whose regions fill it up to its edges. Nothing by default.
  void paintOver(Canvas canvas, Coord coord, Rect plotArea) {}
}
