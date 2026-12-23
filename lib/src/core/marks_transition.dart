import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show listEquals;

import 'core.dart';
import 'mark_morph.dart';

/// The move from the marks on screen to new marks. Nothing fades: every mark
/// turns into another one, or into nothing.
///
/// Marks are paired once, when the transition is created; [at] then only
/// interpolates numbers:
/// - an old and a new mark with the same key, or from layers with the same
///   label (the same series, shown another way), turn into each other. Two
///   lines with different numbers of points move point by point, the one
///   with fewer points first getting extra points along its segments; a line
///   and bars, points whose number changed…, through shapes: see
///   [morphMarks];
/// - an old mark without a new one is absorbed by a new mark of the same
///   color, as points of measures by the bars that replace their line; with
///   none, it shrinks to nothing where it is. A new mark without an old one
///   comes out of an old mark of the same color, or grows from nothing;
/// - texts only turn into texts: those of two [TextMark]s with the same key
///   move from one to the other, each to the same text or else in order, the
///   others growing from nothing or shrinking to it;
/// - marks with three values only turn into marks of the same kind with the
///   same key and as many items; otherwise one fades out as the other fades
///   in.
final class MarksTransition {
  /// [seriesOf] gives the series of a mark from its key: the label of its
  /// layer.
  MarksTransition(
    List<Mark> from,
    List<Mark> to, {
    Map<Object, Object?> seriesOf = const {},
  })  : _to = to,
        _steps = _plan(from, to, seriesOf);

  /// No transition: [marks] are shown as they are.
  MarksTransition.none(List<Mark> marks)
      : _to = marks,
        _steps = [for (final mark in marks) (mark, mark)];

  final List<Mark> _to;

  /// Each mark drawn during the transition, as its start and end states.
  final List<(Mark, Mark)> _steps;

  static List<(Mark, Mark)> _plan(
    List<Mark> from,
    List<Mark> to,
    Map<Object, Object?> seriesOf,
  ) {
    final fromByKey = {for (final mark in from) mark.key: mark};
    final partners = <Mark, Mark>{
      for (final mark in to)
        if (fromByKey[mark.key] case final partner?
            when (partner is TextMark) == (mark is TextMark) &&
                (partner is ContourMark) == (mark is ContourMark) &&
                (partner is Mark3D || mark is Mark3D
                    ? partner.runtimeType == mark.runtimeType
                    : true))
          mark: partner,
    };
    // The same series, under another key: temperatures and rainfalls of a
    // city.
    for (final mark in to) {
      if (partners.containsKey(mark) || !_morphsIntoOthers(mark)) continue;
      final series = seriesOf[mark.key];
      if (series == null) continue;
      final paired = partners.values.toSet();
      final partner = from.where(
        (old) =>
            _morphsIntoOthers(old) &&
            !paired.contains(old) &&
            seriesOf[old.key] == series,
      );
      if (partner.firstOrNull case final partner?) partners[mark] = partner;
    }
    final paired = partners.values.toSet();

    return [
      // Removed marks first, so that they go under the others.
      for (final mark in from)
        if (!paired.contains(mark))
          switch ((mark, _sameColor(mark, to))) {
            (final TextMark text, _) => (text, _shrunk(text)),
            (final ContourMark contour, _) => (contour, _faded(contour)),
            (final Mark3D mark3D, _) => (mark3D, mark3D.withOpacity(0)),
            (_, final into?) => absorbMark(mark, into),
            (_, null) => collapseMark(mark),
          },
      for (final mark in to)
        ...switch ((mark, partners[mark])) {
          // Other levels, or another grid: the new one fades in under the
          // old one during the first half, then the old one fades out over
          // it, so that the plot never shows through both.
          (final ContourMark contour, final ContourMark partner)
              when !canLerpMarks(partner, contour) =>
            [
              (_faded(contour), _faded(contour, opacity: 2)),
              (_faded(partner, opacity: 2), _faded(partner)),
            ],
          // Another number of items: one fades out as the other fades in.
          (final Mark3D mark3D, final Mark3D partner)
              when !canLerpMarks(partner, mark3D) =>
            [
              (partner, partner.withOpacity(0)),
              (mark3D.withOpacity(0), mark3D),
            ],
          (_, final partner?) => [_pair(partner, mark)],
          (final TextMark text, null) => [(_shrunk(text), text)],
          (final ContourMark contour, null) => [(_faded(contour), contour)],
          (final Mark3D mark3D, null) => [(mark3D.withOpacity(0), mark3D)],
          (_, null) => [
              _reversed(switch (_sameColor(mark, from)) {
                final source? => absorbMark(mark, source),
                null => collapseMark(mark),
              }),
            ],
        },
    ];
  }

  static (Mark, Mark) _pair(Mark from, Mark to) => switch ((from, to)) {
        (final TextMark start, final TextMark end) => _alignTexts(start, end),
        (
          RectsMark(itemKeys: final startKeys?),
          RectsMark(itemKeys: final endKeys?),
        )
            when !listEquals(startKeys, endKeys) =>
          _alignRects(from as RectsMark, to as RectsMark),
        (final PathMark start, final PathMark end)
            when start.points.length != end.points.length &&
                start.points.isNotEmpty &&
                end.points.isNotEmpty =>
          _alignLines(start, end),
        _ when canLerpMarks(from, to) => (from, to),
        _ => morphMarks(from, to),
      };

  static (Mark, Mark) _reversed((Mark, Mark) step) => (step.$2, step.$1);

  /// Whether [mark] can turn into a mark of another kind, through shapes:
  /// not a text, a contour, nor a mark with three values.
  static bool _morphsIntoOthers(Mark mark) =>
      mark is! TextMark && mark is! ContourMark && mark is! Mark3D;

  /// Among [marks], the one whose color is closest to that of [mark], when
  /// close enough to be seen as the same series. Transparency does not count:
  /// measures are often a lighter shade of their line. Never a text.
  static Mark? _sameColor(Mark mark, List<Mark> marks) {
    marks = [
      for (final other in marks)
        if (_morphsIntoOthers(other)) other,
    ];
    final color = colorOf(mark);
    double distance(Mark other) {
      final otherColor = colorOf(other);
      return math.sqrt(
        math.pow(color.r - otherColor.r, 2) +
            math.pow(color.g - otherColor.g, 2) +
            math.pow(color.b - otherColor.b, 2),
      );
    }

    final closest = marks.fold<Mark?>(
      null,
      (closest, other) => closest == null || distance(other) < distance(closest)
          ? other
          : closest,
    );
    return closest != null && distance(closest) <= _sameColorDistance
        ? closest
        : null;
  }

  /// Out of √3, between black and white.
  static const _sameColorDistance = 0.1;

  /// [mark] faded out to nothing, or shown as much as [opacity].
  static ContourMark _faded(ContourMark mark, {double opacity = 0}) =>
      ContourMark(
        key: mark.key,
        values: mark.values,
        columns: mark.columns,
        x: mark.x,
        y: mark.y,
        levels: mark.levels,
        bandColors: mark.bandColors,
        lineColors: mark.lineColors,
        lineWidth: mark.lineWidth,
        opacity: opacity,
      );

  /// [mark] with its texts shrunk to nothing, where they are.
  static TextMark _shrunk(TextMark mark) => _copyText(
        mark,
        fontSizes: Float64List(mark.texts.length),
      );

  /// [start] and [end] with the same texts, in the same order: each text of
  /// [end] comes from the text of [start] with the same key when they have
  /// keys; otherwise from the same text of [start], or else from the next
  /// one of [start] left, in order. The others grow from nothing where they
  /// end, and the texts of [start] left shrink to nothing where they are.
  static (TextMark, TextMark) _alignTexts(TextMark start, TextMark end) {
    final unmatched = [for (var i = 0; i < start.texts.length; i++) i];
    final sources = List<int?>.filled(end.texts.length, null);
    final (startKeys, endKeys) = (start.itemKeys, end.itemKeys);
    if (startKeys != null && endKeys != null) {
      for (var j = 0; j < end.texts.length; j++) {
        final same = unmatched.indexWhere((i) => startKeys[i] == endKeys[j]);
        if (same != -1) sources[j] = unmatched.removeAt(same);
      }
    } else {
      for (var j = 0; j < end.texts.length; j++) {
        final same =
            unmatched.indexWhere((i) => start.texts[i] == end.texts[j]);
        if (same != -1) sources[j] = unmatched.removeAt(same);
      }
      for (var j = 0; j < end.texts.length; j++) {
        if (sources[j] == null && unmatched.isNotEmpty) {
          sources[j] = unmatched.removeAt(0);
        }
      }
    }

    final count = end.texts.length + unmatched.length;
    final (startPositions, endPositions) =
        (Float64List(count * 2), Float64List(count * 2));
    final (startSizes, endSizes) = (Float64List(count), Float64List(count));
    final withBounds = start.bounds != null || end.bounds != null;
    final (startBounds, endBounds) =
        (Float64List(count * 4), Float64List(count * 4));
    final texts = <String>[];
    void add(int k, String text, int? from, int? to) {
      texts.add(text);
      // A text that grows or shrinks does it where it is.
      final (fromMark, fromIndex) = from != null ? (start, from) : (end, to!);
      final (toMark, toIndex) = to != null ? (end, to) : (start, from!);
      startPositions
        ..[k * 2] = fromMark.positions[fromIndex * 2]
        ..[k * 2 + 1] = fromMark.positions[fromIndex * 2 + 1];
      endPositions
        ..[k * 2] = toMark.positions[toIndex * 2]
        ..[k * 2 + 1] = toMark.positions[toIndex * 2 + 1];
      startSizes[k] = from == null ? 0 : start.fontSizeAt(from);
      endSizes[k] = to == null ? 0 : end.fontSizeAt(to);
      if (withBounds) {
        startBounds.setAll(k * 4, _boundsAt(fromMark, fromIndex));
        endBounds.setAll(k * 4, _boundsAt(toMark, toIndex));
      }
    }

    for (var j = 0; j < end.texts.length; j++) {
      add(j, end.texts[j], sources[j], j);
    }
    for (final (k, i) in unmatched.indexed) {
      add(end.texts.length + k, start.texts[i], i, null);
    }
    return (
      _copyText(
        start,
        positions: startPositions,
        texts: texts,
        fontSizes: startSizes,
        bounds: withBounds ? startBounds : null,
      ),
      _copyText(
        end,
        positions: endPositions,
        texts: texts,
        fontSizes: endSizes,
        bounds: withBounds ? endBounds : null,
      ),
    );
  }

  /// The rectangle a text of [mark] must fit in; with none, one so large
  /// that any text fits.
  static List<double> _boundsAt(TextMark mark, int index) =>
      switch (mark.bounds) {
        final bounds? => bounds.sublist(index * 4, index * 4 + 4),
        null => const [
            -double.maxFinite,
            -double.maxFinite,
            double.maxFinite,
            double.maxFinite,
          ],
      };

  /// [start] and [end] with the same rectangles, in the same order: each
  /// rectangle moves to the one with the same key. One that comes in grows
  /// along x from nothing, from the right side of the rectangle before it;
  /// one that leaves shrinks the same way, as the slices of a pie or the
  /// parts of a stacked bar make room for each other.
  static (RectsMark, RectsMark) _alignRects(RectsMark start, RectsMark end) {
    final (startKeys, endKeys) = (start.itemKeys!, end.itemKeys!);
    final startIndexOf = {for (final (i, key) in startKeys.indexed) key: i};
    final endIndexOf = {for (final (i, key) in endKeys.indexed) key: i};
    final (startCorners, endCorners) = (<double>[], <double>[]);
    final (startColors, endColors) = (<Color>[], <Color>[]);
    final (startPulls, endPulls) = (<double>[], <double>[]);
    // Where the rectangle before the next one ends, along x.
    var (startEdge, endEdge) = (
      start.corners.isEmpty ? 0.0 : start.corners[0],
      end.corners.isEmpty ? 0.0 : end.corners[0],
    );

    List<double> rect(RectsMark mark, int index) =>
        mark.corners.sublist(index * 4, index * 4 + 4);
    // [mark]'s rectangle [index] shrunk to nothing at [edge], along x.
    List<double> collapsed(RectsMark mark, int index, double edge) => [
          edge,
          mark.corners[index * 4 + 1],
          edge,
          mark.corners[index * 4 + 3],
        ];
    void add(int? from, int? to) {
      final startRect =
          from != null ? rect(start, from) : collapsed(end, to!, startEdge);
      final endRect =
          to != null ? rect(end, to) : collapsed(start, from!, endEdge);
      startCorners.addAll(startRect);
      endCorners.addAll(endRect);
      startColors.add(from != null ? start.colorAt(from) : end.colorAt(to!));
      endColors.add(to != null ? end.colorAt(to) : start.colorAt(from!));
      startPulls.add(from != null ? start.pullAt(from) : 0);
      endPulls.add(to != null ? end.pullAt(to) : 0);
      (startEdge, endEdge) = (startRect[2], endRect[2]);
    }

    var next = 0;
    // The rectangles of [start] that leave, up to [index], in order.
    void addLeaving(int index) {
      for (; next < index; next++) {
        if (!endIndexOf.containsKey(startKeys[next])) add(next, null);
      }
    }

    for (final (j, key) in endKeys.indexed) {
      if (startIndexOf[key] case final i?) {
        addLeaving(i);
        next = math.max(next, i + 1);
        add(i, j);
      } else {
        add(null, j);
      }
    }
    addLeaving(startKeys.length);

    return (
      RectsMark(
        key: start.key,
        corners: Float64List.fromList(startCorners),
        color: start.color,
        colors: startColors,
        pulls: Float64List.fromList(startPulls),
        borderColor: start.borderColor,
        borderWidth: start.borderWidth,
      ),
      RectsMark(
        key: end.key,
        corners: Float64List.fromList(endCorners),
        color: end.color,
        colors: endColors,
        pulls: Float64List.fromList(endPulls),
        borderColor: end.borderColor,
        borderWidth: end.borderWidth,
      ),
    );
  }

  static TextMark _copyText(
    TextMark mark, {
    Float64List? positions,
    List<String>? texts,
    required Float64List fontSizes,
    Float64List? bounds,
  }) =>
      TextMark(
        key: mark.key,
        positions: positions ?? mark.positions,
        texts: texts ?? mark.texts,
        color: mark.color,
        fontSize: mark.fontSize,
        fontSizes: fontSizes,
        offset: mark.offset,
        bounds: bounds ?? mark.bounds,
        outward: mark.outward,
        anchor: mark.anchor,
        keepAll: mark.keepAll,
      );

  static (PathMark, PathMark) _alignLines(PathMark start, PathMark end) {
    final pointCount = math.max(start.points.length, end.points.length) ~/ 2;
    return (
      _copyPath(start, points: densify(start.points, pointCount)),
      _copyPath(end, points: densify(end.points, pointCount)),
    );
  }

  static PathMark _copyPath(PathMark mark, {required Float64List points}) =>
      PathMark(
        key: mark.key,
        points: points,
        color: mark.color,
        strokeWidth: mark.strokeWidth,
        dash: mark.dash,
      );

  /// The marks at [progress], from 0 (old marks) to 1 (new marks).
  List<Mark> at(double progress) {
    if (progress >= 1) return _to;
    return [
      for (final (start, end) in _steps)
        identical(start, end) ? end : lerpMark(start, end, progress),
    ];
  }
}

/// Whether [lerpMark] can move [from] into [to]: same type, same number of
/// points.
bool canLerpMarks(Mark from, Mark to) => switch ((from, to)) {
      (final ShapesMark start, final ShapesMark end) =>
        start.shapes.length == end.shapes.length &&
            [
              for (var i = 0; i < start.shapes.length; i++)
                start.shapes[i].length == end.shapes[i].length,
            ].every((same) => same),
      (final PointsMark start, final PointsMark end) =>
        start.positions.length == end.positions.length,
      (final RectsMark start, final RectsMark end) =>
        start.corners.length == end.corners.length,
      (final PathMark start, final PathMark end) =>
        start.points.length == end.points.length,
      (final TextMark start, final TextMark end) =>
        start.positions.length == end.positions.length &&
            start.texts.length == end.texts.length,
      // The same grid, as many levels, the same ways of drawing them.
      (final ContourMark start, final ContourMark end) =>
        start.columns == end.columns &&
            start.values.length == end.values.length &&
            start.levels.length == end.levels.length &&
            (start.bandColors == null) == (end.bandColors == null) &&
            (start.lineColors == null) == (end.lineColors == null),
      (final Points3DMark start, final Points3DMark end) =>
        start.positions.length == end.positions.length &&
            (start.colors == null) == (end.colors == null),
      (final Path3DMark start, final Path3DMark end) =>
        start.points.length == end.points.length,
      (final SurfaceMark start, final SurfaceMark end) =>
        start.columns == end.columns &&
            start.values.length == end.values.length,
      _ => false,
    };

/// The mark between [from] (progress 0) and [to] (progress 1).
///
/// When [canLerpMarks] is false, the result is [to]: the change is immediate.
Mark lerpMark(Mark from, Mark to, double progress) {
  if (!canLerpMarks(from, to)) return to;
  return switch ((from, to)) {
    (final PointsMark start, final PointsMark end) => PointsMark(
        key: end.key,
        positions: _lerpCoordinates(start.positions, end.positions, progress),
        color: Color.lerp(start.color, end.color, progress)!,
        radius: lerpDouble(start.radius, end.radius, progress)!,
        radii: start.radii == null && end.radii == null
            ? null
            : _lerpCoordinates(_radiiOf(start), _radiiOf(end), progress),
        shape: end.shape,
      ),
    (final PathMark start, final PathMark end) => PathMark(
        key: end.key,
        points: _lerpCoordinates(start.points, end.points, progress),
        color: Color.lerp(start.color, end.color, progress)!,
        strokeWidth: lerpDouble(start.strokeWidth, end.strokeWidth, progress)!,
        dash: end.dash,
      ),
    (final RectsMark start, final RectsMark end) => RectsMark(
        key: end.key,
        corners: _lerpCoordinates(start.corners, end.corners, progress),
        color: Color.lerp(start.color, end.color, progress)!,
        colors: _lerpColors(
          start.colors,
          end.colors,
          start.corners.length ~/ 4,
          start.colorAt,
          end.colorAt,
          progress,
        ),
        pulls: start.pulls == null && end.pulls == null
            ? null
            : _lerpCoordinates(_pullsOf(start), _pullsOf(end), progress),
        borderColor: Color.lerp(start.borderColor, end.borderColor, progress)!,
        borderWidth: lerpDouble(start.borderWidth, end.borderWidth, progress)!,
      ),
    (final TextMark start, final TextMark end) => TextMark(
        key: end.key,
        positions: _lerpCoordinates(start.positions, end.positions, progress),
        texts: end.texts,
        color: Color.lerp(start.color, end.color, progress)!,
        fontSize: lerpDouble(start.fontSize, end.fontSize, progress)!,
        fontSizes: start.fontSizes == null && end.fontSizes == null
            ? null
            : _lerpCoordinates(
                _fontSizesOf(start),
                _fontSizesOf(end),
                progress,
              ),
        offset: Offset.lerp(start.offset, end.offset, progress)!,
        bounds: switch ((start.bounds, end.bounds)) {
          (final from?, final to?) => _lerpCoordinates(from, to, progress),
          _ => end.bounds,
        },
        outward: end.outward,
        anchor: end.anchor,
        keepAll: end.keepAll,
      ),
    (final ContourMark start, final ContourMark end) => ContourMark(
        key: end.key,
        // The same grid when it does not move, so that its contours are not
        // worked out again: a fade.
        values: identical(start.values, end.values)
            ? end.values
            : _lerpCoordinates(start.values, end.values, progress),
        columns: end.columns,
        x: start.x == end.x ? end.x : _lerpRange(start.x, end.x, progress),
        y: start.y == end.y ? end.y : _lerpRange(start.y, end.y, progress),
        levels: listEquals(start.levels, end.levels)
            ? end.levels
            : [
                for (var i = 0; i < end.levels.length; i++)
                  lerpDouble(start.levels[i], end.levels[i], progress)!,
              ],
        bandColors: _lerpColorList(start.bandColors, end.bandColors, progress),
        lineColors: _lerpColorList(start.lineColors, end.lineColors, progress),
        lineWidth: lerpDouble(start.lineWidth, end.lineWidth, progress)!,
        opacity: lerpDouble(start.opacity, end.opacity, progress)!,
      ),
    (final ShapesMark start, final ShapesMark end) => ShapesMark(
        key: end.key,
        shapes: [
          for (var i = 0; i < end.shapes.length; i++)
            _lerpCoordinates(start.shapes[i], end.shapes[i], progress),
        ],
        color: Color.lerp(start.color, end.color, progress)!,
        strokeWidths:
            _lerpCoordinates(start.strokeWidths, end.strokeWidths, progress),
        colors: _lerpColors(
          start.colors,
          end.colors,
          end.shapes.length,
          start.colorAt,
          end.colorAt,
          progress,
        ),
      ),
    (final Points3DMark start, final Points3DMark end) => Points3DMark(
        key: end.key,
        positions: _lerpCoordinates(start.positions, end.positions, progress),
        color: Color.lerp(start.color, end.color, progress)!,
        colors: _lerpColorList(start.colors, end.colors, progress),
        radius: lerpDouble(start.radius, end.radius, progress)!,
        shadows: end.shadows,
        opacity: lerpDouble(start.opacity, end.opacity, progress)!,
      ),
    (final Path3DMark start, final Path3DMark end) => Path3DMark(
        key: end.key,
        points: _lerpCoordinates(start.points, end.points, progress),
        color: Color.lerp(start.color, end.color, progress)!,
        strokeWidth: lerpDouble(start.strokeWidth, end.strokeWidth, progress)!,
        shadows: end.shadows,
        opacity: lerpDouble(start.opacity, end.opacity, progress)!,
      ),
    (final SurfaceMark start, final SurfaceMark end) => SurfaceMark(
        key: end.key,
        values: identical(start.values, end.values)
            ? end.values
            : _lerpCoordinates(start.values, end.values, progress),
        columns: end.columns,
        x: start.x == end.x ? end.x : _lerpRange(start.x, end.x, progress),
        y: start.y == end.y ? end.y : _lerpRange(start.y, end.y, progress),
        xs: _lerpPlaces(start.xs, end.xs, progress),
        ys: _lerpPlaces(start.ys, end.ys, progress),
        colors: _lerpColorList(start.colors, end.colors, progress)!,
        meshColor: switch ((start.meshColor, end.meshColor)) {
          (final from?, final to?) => Color.lerp(from, to, progress),
          (final from?, null) => Color.lerp(from, from.withAlpha(0), progress),
          (null, final to?) => Color.lerp(to.withAlpha(0), to, progress),
          (null, null) => null,
        },
        meshWidth: lerpDouble(start.meshWidth, end.meshWidth, progress)!,
        // As many levels: the lines move with them; otherwise the new ones.
        levels: start.levels.length == end.levels.length
            ? [
                for (var i = 0; i < end.levels.length; i++)
                  lerpDouble(start.levels[i], end.levels[i], progress)!,
              ]
            : end.levels,
        levelColor: Color.lerp(start.levelColor, end.levelColor, progress)!,
        levelWidth: lerpDouble(start.levelWidth, end.levelWidth, progress)!,
        opacity: lerpDouble(start.opacity, end.opacity, progress)!,
      ),
    _ => to,
  };
}

/// The coordinates between [start] and [end], or [end] when one of them is
/// evenly spread and has none.
Float64List? _lerpPlaces(
  Float64List? start,
  Float64List? end,
  double progress,
) =>
    start == null || end == null || identical(start, end)
        ? end
        : _lerpCoordinates(start, end, progress);

/// The color of each of [count] items between [start] and [end], or null
/// when the items of neither have their own: they have that of their mark.
List<Color>? _lerpColors(
  List<Color>? start,
  List<Color>? end,
  int count,
  Color Function(int index) startColorAt,
  Color Function(int index) endColorAt,
  double progress,
) =>
    start == null && end == null
        ? null
        : [
            for (var i = 0; i < count; i++)
              Color.lerp(startColorAt(i), endColorAt(i), progress)!,
          ];

DataRange _lerpRange(DataRange start, DataRange end, double progress) => (
      min: lerpDouble(start.min, end.min, progress)!,
      max: lerpDouble(start.max, end.max, progress)!,
    );

/// Each color of [start] moving to the one of [end], or null when neither
/// has colors.
List<Color>? _lerpColorList(
  List<Color>? start,
  List<Color>? end,
  double progress,
) {
  if (start == null || end == null) return end ?? start;
  return [
    for (var i = 0; i < end.length; i++)
      Color.lerp(start[i], end[i], progress)!,
  ];
}

/// The pull of each rectangle of [mark].
Float64List _pullsOf(RectsMark mark) =>
    mark.pulls ?? Float64List(mark.corners.length ~/ 4);

/// The size of each text of [mark].
Float64List _fontSizesOf(TextMark mark) {
  if (mark.fontSizes case final sizes?) return sizes;
  final count = mark.texts.length;
  return Float64List(count)..fillRange(0, count, mark.fontSize);
}

/// The radius of each point of [mark].
Float64List _radiiOf(PointsMark mark) {
  if (mark.radii case final radii?) return radii;
  final count = mark.positions.length ~/ 2;
  return Float64List(count)..fillRange(0, count, mark.radius);
}

Float64List _lerpCoordinates(
  Float64List start,
  Float64List end,
  double progress,
) {
  final coordinates = Float64List(end.length);
  for (var i = 0; i < end.length; i++) {
    coordinates[i] = start[i] + (end[i] - start[i]) * progress;
  }
  return coordinates;
}

/// Adds points along a polyline ([points] is `x0, y0, x1, y1, …`) until it has
/// [pointCount] points, without changing its shape.
///
/// Every original point is kept, and the new ones are spread evenly over the
/// segments: a line drawn through the result looks exactly the same. This is
/// what lets a line of 2 points morph into a line of 61: at the start of the
/// transition, 59 of the 61 points sit on the 2-point line.
Float64List densify(Float64List points, int pointCount) {
  final originalCount = points.length ~/ 2;
  assert(
    pointCount >= originalCount,
    'Cannot densify $originalCount points into $pointCount',
  );
  if (pointCount == originalCount) return points;

  final densified = Float64List(pointCount * 2);
  var written = 0;
  void add(double x, double y) {
    densified[written++] = x;
    densified[written++] = y;
  }

  // A single point has no segment to put new points on: repeat it.
  if (originalCount == 1) {
    for (var i = 0; i < pointCount; i++) {
      add(points[0], points[1]);
    }
    return densified;
  }

  final segmentCount = originalCount - 1;
  final extraCount = pointCount - originalCount;
  for (var segment = 0; segment < segmentCount; segment++) {
    final (startX, startY) = (points[segment * 2], points[segment * 2 + 1]);
    final (endX, endY) = (points[segment * 2 + 2], points[segment * 2 + 3]);
    // The first `extraCount % segmentCount` segments take one more point, so
    // that the extra points add up to exactly extraCount.
    final extraInSegment = extraCount ~/ segmentCount +
        (segment < extraCount % segmentCount ? 1 : 0);

    add(startX, startY);
    for (var i = 1; i <= extraInSegment; i++) {
      final fraction = i / (extraInSegment + 1);
      add(
        startX + (endX - startX) * fraction,
        startY + (endY - startY) * fraction,
      );
    }
  }
  add(points[points.length - 2], points[points.length - 1]);
  return densified;
}
