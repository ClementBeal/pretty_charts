import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'binning.dart';
import 'color_scale.dart';
import 'contours.dart';
import 'core.dart';

/// A vector field: the vector (u, v) at each point (x, y) of the plane, as
/// the wind or the current at each place.
typedef VectorField = (double u, double v) Function(double x, double y);

/// An arrow of a [QuiverLayer]: where it starts, and its vector.
typedef QuiverArrow = ({double x, double y, double u, double v});

/// A vector field as arrows: an arrow at each point (x, y), pointing along
/// its vector (u, v), as long as it is strong. The wind over a map, the
/// slope of a function.
///
/// The arrows come as four lists, or from a [VectorField] computed on a
/// grid:
///
/// ```dart
/// QuiverLayer.function(
///   (x, y) => (-y, x),
///   key: 'whirl',
///   x: (min: -2, max: 2),
///   y: (min: -2, max: 2),
///   color: Colors.indigo,
/// )
/// ```
///
/// An arrow goes from (x, y) to (x + u × [scale], y + v × [scale]), in data
/// units. By default, the scale makes the longest arrow almost as long as
/// the space between two arrows. Its head is worked out where the plot is
/// [aspectRatio] wide and 1 high and shows the range of the arrows, so that
/// it is not stretched there.
///
/// With a [colorScale], each arrow is colored by its length, from the
/// shortest to the longest: a `ColorBar.blend` with [magnitudeRange] tells
/// what the colors stand for. The pointer hits an arrow: its [ChartHit] has
/// its [QuiverArrow] as item.
final class QuiverLayer extends ChartLayer {
  const QuiverLayer({
    required super.key,
    required List<double> x,
    required List<double> y,
    required List<double> u,
    required List<double> v,
    this.color = const Color(0xFF1F77B4),
    this.colorScale,
    this.scale,
    this.aspectRatio = 1,
    this.label,
  })  : _x = x,
        _y = y,
        _u = u,
        _v = v,
        _field = null,
        _xRange = null,
        _yRange = null,
        _resolution = 0;

  /// [field] is computed at [resolution] points along x and along y,
  /// covering [x] and [y].
  const QuiverLayer.function(
    VectorField field, {
    required super.key,
    required DataRange x,
    required DataRange y,
    int resolution = 15,
    this.color = const Color(0xFF1F77B4),
    this.colorScale,
    this.scale,
    this.aspectRatio = 1,
    this.label,
  })  : _field = field,
        _xRange = x,
        _yRange = y,
        _resolution = resolution,
        _x = null,
        _y = null,
        _u = null,
        _v = null;

  final List<double>? _x;
  final List<double>? _y;
  final List<double>? _u;
  final List<double>? _v;
  final VectorField? _field;
  final DataRange? _xRange;
  final DataRange? _yRange;
  final int _resolution;

  /// Of every arrow, unless [colorScale] colors them.
  final Color color;

  /// The colors of the lengths of the arrows, from the shortest to the
  /// longest, or null for [color].
  final ColorScale? colorScale;

  /// How long an arrow is in data units for a vector of length 1; by
  /// default, so that the longest arrow is almost as long as the space
  /// between two arrows.
  final double? scale;

  /// The width of the plot over its height: 2 for a plot twice as wide as
  /// it is high.
  final double aspectRatio;

  /// The name of the layer in a `ChartLegend`; left out of it when null.
  final String? label;

  /// Every arrow, row by row for a field.
  List<QuiverArrow> get arrows {
    if (_field case final field?) {
      final count = math.max(2, _resolution);
      return [
        for (var j = 0; j < count; j++)
          for (var i = 0; i < count; i++)
            _arrowOf(
              field,
              stepAcross(_xRange!, i, count),
              stepAcross(_yRange!, j, count),
            ),
      ];
    }
    final (x, y, u, v) = (_x!, _y!, _u!, _v!);
    assert(
      y.length == x.length && u.length == x.length && v.length == x.length,
      'x, y, u and v must have the same length',
    );
    return [
      for (var i = 0; i < x.length; i++) (x: x[i], y: y[i], u: u[i], v: v[i]),
    ];
  }

  static QuiverArrow _arrowOf(VectorField field, double x, double y) {
    final (u, v) = field(x, y);
    return (x: x, y: y, u: u, v: v);
  }

  /// From the shortest vector to the longest, or null when there is none.
  DataRange? get magnitudeRange =>
      finiteRangeOf([for (final arrow in arrows) _lengthOf(arrow)]);

  static double _lengthOf(QuiverArrow arrow) =>
      math.sqrt(arrow.u * arrow.u + arrow.v * arrow.v);

  @override
  LegendEntry? get legendEntry => switch (label) {
        final label? => (
            label: label,
            symbol: LegendSymbol.line,
            color: colorScale?.at(1) ?? color,
          ),
        null => null,
      };

  @override
  QuiverArrow? itemAt(int index) => arrows.elementAtOrNull(index);

  @override
  List<Mark> build() {
    final arrows = this.arrows;
    final xSpan = _spanOf(arrows.map((arrow) => arrow.x));
    final ySpan = _spanOf(arrows.map((arrow) => arrow.y));
    // Into the plot, [aspectRatio] wide and 1 high, and back.
    Offset toPlot(double x, double y) =>
        Offset(x / xSpan * aspectRatio, y / ySpan);
    final spacing = math.sqrt(aspectRatio / math.max(1, arrows.length));

    var longest = 0.0;
    for (final arrow in arrows) {
      final length = toPlot(arrow.u, arrow.v).distance;
      if (length.isFinite) longest = math.max(longest, length);
    }
    final scale = this.scale ?? (longest > 0 ? 0.9 * spacing / longest : 0.0);

    final shapes = <Float64List>[];
    for (final arrow in arrows) {
      final tail = toPlot(arrow.x, arrow.y);
      final vector = toPlot(arrow.u, arrow.v) * scale;
      final length = vector.distance;
      if (!length.isFinite || length == 0 || !tail.isFinite) {
        // Nothing to draw, but an item all the same, for the indices.
        shapes.add(
          Float64List.fromList([
            for (var i = 0; i < 7; i++) ...[arrow.x, arrow.y]
          ]),
        );
        continue;
      }
      final along = vector / length;
      final across = Offset(-along.dy, along.dx);
      final headLength = math.min(0.35 * length, 0.25 * spacing);
      final headHalfWidth = headLength * 0.6;
      final shaftHalfWidth = headHalfWidth * 0.35;
      final tip = tail + vector;
      final neck = tip - along * headLength;
      shapes.add(
        Float64List.fromList([
          for (final point in [
            tail + across * shaftHalfWidth,
            neck + across * shaftHalfWidth,
            neck + across * headHalfWidth,
            tip,
            neck - across * headHalfWidth,
            neck - across * shaftHalfWidth,
            tail - across * shaftHalfWidth,
          ]) ...[
            point.dx / aspectRatio * xSpan,
            point.dy * ySpan,
          ],
        ]),
      );
    }

    final colorScale = this.colorScale;
    final range = magnitudeRange;
    return [
      ShapesMark(
        key: key,
        shapes: shapes,
        color: colorScale?.at(1) ?? color,
        colors: colorScale == null || range == null
            ? null
            : [
                for (final arrow in arrows)
                  colorScale.at(positionIn(range, _lengthOf(arrow))),
              ],
        strokeWidths: Float64List(shapes.length),
      ),
    ];
  }

  /// The length of the range of [values], or 1 when it has none.
  static double _spanOf(Iterable<double> values) =>
      switch (finiteRangeOf(values)) {
        (:final min, :final max) when max > min => max - min,
        _ => 1,
      };
}
