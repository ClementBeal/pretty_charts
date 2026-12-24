import 'package:flutter/foundation.dart' show listEquals;

import 'core.dart';

/// Whether [a] and [b] draw the same thing, from the same data.
bool sameMarks(List<Mark> a, List<Mark> b) {
  if (identical(a, b)) return true;
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!_sameMark(a[i], b[i])) return false;
  }
  return true;
}

bool _sameMark(Mark a, Mark b) =>
    identical(a, b) ||
    a.key == b.key &&
        switch ((a, b)) {
          (final PathMark a, final PathMark b) => a.color == b.color &&
              a.strokeWidth == b.strokeWidth &&
              listEquals(a.dash, b.dash) &&
              listEquals(a.points, b.points),
          (final PointsMark a, final PointsMark b) => a.color == b.color &&
              a.radius == b.radius &&
              a.shape == b.shape &&
              listEquals(a.radii, b.radii) &&
              listEquals(a.positions, b.positions),
          (final RectsMark a, final RectsMark b) => a.color == b.color &&
              a.borderColor == b.borderColor &&
              a.borderWidth == b.borderWidth &&
              listEquals(a.colors, b.colors) &&
              listEquals(a.itemKeys, b.itemKeys) &&
              listEquals(a.pulls, b.pulls) &&
              listEquals(a.corners, b.corners),
          (final ShapesMark a, final ShapesMark b) => a.color == b.color &&
              listEquals(a.colors, b.colors) &&
              listEquals(a.strokeWidths, b.strokeWidths) &&
              _sameLists(a.shapes, b.shapes),
          (final TextMark a, final TextMark b) => a.color == b.color &&
              a.fontSize == b.fontSize &&
              a.offset == b.offset &&
              a.outward == b.outward &&
              a.anchor == b.anchor &&
              a.keepAll == b.keepAll &&
              listEquals(a.fontSizes, b.fontSizes) &&
              listEquals(a.itemKeys, b.itemKeys) &&
              listEquals(a.bounds, b.bounds) &&
              listEquals(a.texts, b.texts) &&
              listEquals(a.positions, b.positions),
          (final ContourMark a, final ContourMark b) =>
            a.columns == b.columns &&
                a.x == b.x &&
                a.y == b.y &&
                a.lineWidth == b.lineWidth &&
                a.opacity == b.opacity &&
                listEquals(a.levels, b.levels) &&
                listEquals(a.bandColors, b.bandColors) &&
                listEquals(a.lineColors, b.lineColors) &&
                listEquals(a.values, b.values),
          (final Points3DMark a, final Points3DMark b) => a.color == b.color &&
              a.radius == b.radius &&
              a.shadows == b.shadows &&
              a.opacity == b.opacity &&
              listEquals(a.colors, b.colors) &&
              listEquals(a.positions, b.positions),
          (final Path3DMark a, final Path3DMark b) => a.color == b.color &&
              a.strokeWidth == b.strokeWidth &&
              a.shadows == b.shadows &&
              a.opacity == b.opacity &&
              listEquals(a.points, b.points),
          (final SurfaceMark a, final SurfaceMark b) =>
            a.columns == b.columns &&
                a.x == b.x &&
                a.y == b.y &&
                a.meshColor == b.meshColor &&
                a.meshWidth == b.meshWidth &&
                a.levelColor == b.levelColor &&
                a.levelWidth == b.levelWidth &&
                a.opacity == b.opacity &&
                listEquals(a.levels, b.levels) &&
                listEquals(a.xs, b.xs) &&
                listEquals(a.ys, b.ys) &&
                listEquals(a.colors, b.colors) &&
                listEquals(a.values, b.values),
          _ => false,
        };

bool _sameLists(List<List<double>> a, List<List<double>> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (!listEquals(a[i], b[i])) return false;
  }
  return true;
}
