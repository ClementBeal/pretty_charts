import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';

/// Draws [marks], marks with three values, through [coord]: their items all
/// together, the farthest first, so that the nearest hide them. A point
/// behind a surface is hidden by it, one in front of it hides it.
///
/// In a coord with two axes, z is left out: the items are drawn as seen from
/// above, in the order of the marks.
///
/// Each point, each piece of a line and each cell of a surface is drawn at
/// its average depth, as a painter would. Lines are cut into pieces a few
/// pixels long, so that a line going through a surface disappears where it
/// goes under: give or take the size of a cell of the surface, and of a
/// point, which is drawn whole in front of or behind what it touches.
void paint3DMarks(
  Canvas canvas,
  List<Mark3D> marks,
  Coord coord,
  Rect plotArea,
) {
  if (marks.isEmpty) return;
  final projected = [
    for (final mark in marks)
      _Projected.of(
        mark is Path3DMark && coord is Coord3D
            ? _cutIntoPieces(mark, coord, plotArea)
            : mark,
        coord,
        plotArea,
      ),
  ];

  // The items of every mark, as (mark, item, depth), sorted from the
  // farthest.
  final items = <_Item>[];
  for (final (m, mark) in projected.indexed) {
    switch (mark.mark) {
      case Points3DMark():
        for (var i = 0; i < mark.count; i++) {
          if (mark.isFinite(i)) items.add(_Item(m, i, mark.depths[i]));
        }
      case Path3DMark():
        for (var i = 0; i + 1 < mark.count; i++) {
          if (mark.isFinite(i) && mark.isFinite(i + 1)) {
            items.add(_Item(m, i, (mark.depths[i] + mark.depths[i + 1]) / 2));
          }
        }
      case SurfaceMark(:final columns, :final rows):
        for (var row = 0; row + 1 < rows; row++) {
          for (var column = 0; column + 1 < columns; column++) {
            final corner = row * columns + column;
            if (mark.cellDepth(corner, columns) case final depth?) {
              items.add(_Item(m, corner, depth));
            }
          }
        }
    }
  }
  // Without depths, the order of the marks: stable, by mark then item.
  if (coord is Coord3D) {
    items.sort((a, b) => b.depth.compareTo(a.depth));
  }

  // Consecutive items of the same mark are drawn in one call.
  var start = 0;
  while (start < items.length) {
    var end = start + 1;
    while (end < items.length && items[end].mark == items[start].mark) {
      end++;
    }
    projected[items[start].mark].paint(canvas, items, start, end);
    start = end;
  }
}

/// [line] with points added along its segments, so that none is longer
/// than [_pieceLength] on screen: each piece is drawn at its own depth.
Path3DMark _cutIntoPieces(Path3DMark line, Coord3D coord, Rect plotArea) {
  final points = line.points;
  final count = line.length;
  if (count < 2) return line;
  final pixels = [
    for (var i = 0; i < count; i++)
      coord
          .project3D(
              points[i * 3], points[i * 3 + 1], points[i * 3 + 2], plotArea)
          .pixel,
  ];
  // How many pieces each segment is cut into.
  final pieces = [
    for (var i = 0; i + 1 < count; i++)
      switch ((pixels[i + 1] - pixels[i]).distance / _pieceLength) {
        final ratio when ratio.isFinite =>
          ratio.ceil().clamp(1, _maxPiecesPerSegment),
        _ => 1,
      },
  ];
  final total = pieces.fold(1, (sum, pieces) => sum + pieces);
  if (total == count) return line;

  final cut = Float64List(total * 3);
  var written = 0;
  for (var i = 0; i + 1 < count; i++) {
    for (var piece = 0; piece < pieces[i]; piece++) {
      final fraction = piece / pieces[i];
      for (var axis = 0; axis < 3; axis++) {
        final (start, end) = (points[i * 3 + axis], points[i * 3 + 3 + axis]);
        cut[written++] = start + (end - start) * fraction;
      }
    }
  }
  cut.setRange(written, written + 3, points, (count - 1) * 3);
  return Path3DMark(
    key: line.key,
    points: cut,
    color: line.color,
    strokeWidth: line.strokeWidth,
    opacity: line.opacity,
  );
}

/// In pixels: short enough for a line to go under a surface about where it
/// crosses it.
const _pieceLength = 6.0;

/// A segment crossing the whole plot needs no more.
const _maxPiecesPerSegment = 256;

/// An item of a mark, drawn at [depth]: a point, the segment from point
/// [index] to the next one, or the cell of a surface whose bottom left
/// corner is point [index].
final class _Item {
  const _Item(this.mark, this.index, this.depth);

  final int mark;
  final int index;
  final double depth;
}

/// A mark with the pixel and depth of each of its points.
final class _Projected {
  _Projected(this.mark, this.pixels, this.depths);

  factory _Projected.of(Mark3D mark, Coord coord, Rect plotArea) {
    final coordinates = switch (mark) {
      Points3DMark(:final positions) => positions,
      Path3DMark(:final points) => points,
      SurfaceMark() => _surfacePoints(mark),
    };
    final count = coordinates.length ~/ 3;
    final pixels = Float32List(count * 2);
    final depths = Float64List(count);
    for (var i = 0; i < count; i++) {
      final (x, y, z) =
          (coordinates[i * 3], coordinates[i * 3 + 1], coordinates[i * 3 + 2]);
      final (:pixel, :depth) = project3DPoint(coord, x, y, z, plotArea);
      pixels[i * 2] = pixel.dx;
      pixels[i * 2 + 1] = pixel.dy;
      depths[i] = depth;
    }
    return _Projected(mark, pixels, depths);
  }

  final Mark3D mark;

  /// `x0, y0, x1, y1, …`, in pixels.
  final Float32List pixels;
  final Float64List depths;

  int get count => depths.length;

  bool isFinite(int index) =>
      pixels[index * 2].isFinite &&
      pixels[index * 2 + 1].isFinite &&
      depths[index].isFinite;

  Offset pixelAt(int index) => Offset(pixels[index * 2], pixels[index * 2 + 1]);

  /// The average depth of the cell whose bottom left corner is [corner], or
  /// null when one of its corners has no value or no place.
  double? cellDepth(int corner, int columns) {
    var depth = 0.0;
    for (final i in _cellCorners(corner, columns)) {
      if (!isFinite(i)) return null;
      depth += depths[i];
    }
    return depth / 4;
  }

  void paint(Canvas canvas, List<_Item> items, int start, int end) {
    final opacity = mark.opacity.clamp(0.0, 1.0);
    if (opacity == 0) return;
    switch (mark) {
      case final Points3DMark points:
        _paintPoints(canvas, points, items, start, end, opacity);
      case final Path3DMark path:
        _paintSegments(canvas, path, items, start, end, opacity);
      case final SurfaceMark surface:
        _paintCells(canvas, surface, items, start, end, opacity);
    }
  }

  void _paintPoints(
    Canvas canvas,
    Points3DMark mark,
    List<_Item> items,
    int start,
    int end,
    double opacity,
  ) {
    if (mark.colors == null) {
      final positions = Float32List((end - start) * 2);
      for (var k = start; k < end; k++) {
        final i = items[k].index;
        positions[(k - start) * 2] = pixels[i * 2];
        positions[(k - start) * 2 + 1] = pixels[i * 2 + 1];
      }
      // A round cap as wide as the point draws it as a disc.
      canvas.drawRawPoints(
        PointMode.points,
        positions,
        Paint()
          ..color = _faded(mark.color, opacity)
          ..strokeWidth = mark.radius * 2
          ..strokeCap = StrokeCap.round,
      );
      return;
    }
    final paint = Paint();
    for (var k = start; k < end; k++) {
      final i = items[k].index;
      canvas.drawCircle(
        pixelAt(i),
        mark.radius,
        paint..color = _faded(mark.colorAt(i), opacity),
      );
    }
  }

  void _paintSegments(
    Canvas canvas,
    Path3DMark mark,
    List<_Item> items,
    int start,
    int end,
    double opacity,
  ) {
    final segments = Float32List((end - start) * 4);
    for (var k = start; k < end; k++) {
      final i = items[k].index;
      segments.setRange((k - start) * 4, (k - start + 1) * 4, pixels, i * 2);
    }
    // Round caps join the segments of the line where they meet.
    canvas.drawRawPoints(
      PointMode.lines,
      segments,
      Paint()
        ..color = _faded(mark.color, opacity)
        ..strokeWidth = mark.strokeWidth
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintCells(
    Canvas canvas,
    SurfaceMark mark,
    List<_Item> items,
    int start,
    int end,
    double opacity,
  ) {
    final columns = mark.columns;
    final meshColor = mark.meshColor;
    if (meshColor != null && mark.meshWidth > 0) {
      // Each cell with its outline, so that the mesh of the cells behind
      // does not show through those in front. Slower than all the cells in
      // one call.
      final fill = Paint();
      final outline = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = mark.meshWidth
        ..strokeJoin = StrokeJoin.round
        ..color = _faded(meshColor, opacity);
      for (var k = start; k < end; k++) {
        final corner = items[k].index;
        final corners = _cellCorners(corner, columns);
        final shade = _shade(corners);
        var color = Color.lerp(
          Color.lerp(mark.colors[corners[0]], mark.colors[corners[1]], 0.5),
          Color.lerp(mark.colors[corners[2]], mark.colors[corners[3]], 0.5),
          0.5,
        )!;
        color = _faded(_shaded(color, shade), opacity);
        final path = Path()
          ..moveTo(pixels[corners[0] * 2], pixels[corners[0] * 2 + 1]);
        for (final i in corners.skip(1)) {
          path.lineTo(pixels[i * 2], pixels[i * 2 + 1]);
        }
        path.close();
        canvas
          ..drawPath(path, fill..color = color)
          ..drawPath(path, outline);
      }
      return;
    }

    // Two triangles per cell, in one call: the colors blend across each
    // cell, and the cells meet without seams.
    final count = end - start;
    final positions = Float32List(count * 12);
    final colors = Int32List(count * 6);
    var written = 0;
    for (var k = start; k < end; k++) {
      final corners = _cellCorners(items[k].index, columns);
      final shade = _shade(corners);
      // Bottom left, bottom right, top right; bottom left, top right, top
      // left.
      for (final c in const [0, 1, 2, 0, 2, 3]) {
        final i = corners[c];
        positions[written * 2] = pixels[i * 2];
        positions[written * 2 + 1] = pixels[i * 2 + 1];
        colors[written] =
            _faded(_shaded(mark.colors[i], shade), opacity).toARGB32();
        written++;
      }
    }
    canvas.drawVertices(
      Vertices.raw(VertexMode.triangles, positions, colors: colors),
      BlendMode.dst,
      Paint(),
    );
  }

  /// How lit the cell with [corners] is, from -1 (in its own shadow) to
  /// about 0.2 (facing the light): 0 when it faces the viewer, as a surface
  /// seen from above, flat, keeps its own colors.
  double _shade(List<int> corners) {
    // Its diagonals, x to the right, y up and z towards the viewer.
    final (a, b, c, d) = (corners[0], corners[1], corners[2], corners[3]);
    final (ux, uy, uz) = (
      pixels[c * 2] - pixels[a * 2],
      pixels[a * 2 + 1] - pixels[c * 2 + 1],
      depths[a] - depths[c],
    );
    final (vx, vy, vz) = (
      pixels[d * 2] - pixels[b * 2],
      pixels[b * 2 + 1] - pixels[d * 2 + 1],
      depths[b] - depths[d],
    );
    final (nx, ny, nz) =
        (uy * vz - uz * vy, uz * vx - ux * vz, ux * vy - uy * vx);
    final length = math.sqrt(nx * nx + ny * ny + nz * nz);
    if (length == 0) return 0;
    // Seen from either side, a cell is lit the same.
    final lit = (nx * _lightX + ny * _lightY + nz * _lightZ).abs() / length;
    return lit - _lightZ;
  }
}

/// Where the light comes from, as seen from the viewer: the upper left,
/// behind them.
const _lightX = -0.35;
const _lightY = 0.5;
final _lightZ = math.sqrt(1 - _lightX * _lightX - _lightY * _lightY);

/// [color] lit by [shade]: lighter facing the light, darker away from it.
Color _shaded(Color color, double shade) => shade >= 0
    ? Color.lerp(color, const Color(0xFFFFFFFF), shade * 0.8)!
    : Color.lerp(color, const Color(0xFF000000), -shade * 0.6)!;

Color _faded(Color color, double opacity) =>
    opacity >= 1 ? color : color.withValues(alpha: color.a * opacity);

/// The corners of the cell whose bottom left corner is [corner], around it:
/// bottom left, bottom right, top right, top left.
List<int> _cellCorners(int corner, int columns) =>
    [corner, corner + 1, corner + columns + 1, corner + columns];

/// The x, y and z of each point of the grid of [mark], interleaved.
Float64List _surfacePoints(SurfaceMark mark) {
  final (columns, rows) = (mark.columns, mark.rows);
  final points = Float64List(columns * rows * 3);
  for (var row = 0; row < rows; row++) {
    for (var column = 0; column < columns; column++) {
      final i = row * columns + column;
      points[i * 3] = mark.xAt(column);
      points[i * 3 + 1] = mark.yAt(row);
      points[i * 3 + 2] = mark.values[i];
    }
  }
  return points;
}

/// Where ([x], [y], [z]) is seen through [coord], and its depth: through a
/// [Coord3D] as it projects it; through a coord with two axes, (x, y) at a
/// depth of 0.
({Offset pixel, double depth}) project3DPoint(
  Coord coord,
  double x,
  double y,
  double z,
  Rect plotArea,
) {
  if (coord is Coord3D) return coord.project3D(x, y, z, plotArea);
  return (pixel: coord.project(x, y, plotArea), depth: 0.0);
}

/// The item of [marks] under [position], or null: the nearest one to the
/// viewer among the points and cells it is on, unless a point within
/// [maxDistance] pixels of it is in front of them.
ChartHit? hitTest3DMarks(
  List<Mark3D> marks,
  Offset position,
  Coord coord,
  Rect plotArea, {
  required double maxDistance,
}) {
  // Under the position, the nearest to the viewer.
  ({ChartHit hit, double depth})? covering;
  // Around it, the closest.
  ({ChartHit hit, double depth})? near;
  var nearDistance = maxDistance;

  void cover(ChartHit hit, double depth) {
    if (covering == null || depth < covering!.depth) {
      covering = (hit: hit, depth: depth);
    }
  }

  for (final mark in marks) {
    if (mark.opacity <= 0) continue;
    final projected = _Projected.of(mark, coord, plotArea);
    switch (mark) {
      case Points3DMark(positions: final coordinates) ||
            Path3DMark(points: final coordinates):
        // Inside a point counts as on it; a line is only near.
        final pointRadius = mark is Points3DMark ? mark.radius : 0.0;
        for (var i = 0; i < projected.count; i++) {
          if (!projected.isFinite(i)) continue;
          final hit = ChartHit(
            mark: mark,
            index: i,
            x: coordinates[i * 3],
            y: coordinates[i * 3 + 1],
            z: coordinates[i * 3 + 2],
          );
          final distance =
              (projected.pixelAt(i) - position).distance - pointRadius;
          if (distance <= 0) {
            cover(hit, projected.depths[i]);
          } else if (distance < nearDistance) {
            nearDistance = distance;
            near = (hit: hit, depth: projected.depths[i]);
          }
        }
      case SurfaceMark(:final columns, :final rows, :final values):
        for (var row = 0; row + 1 < rows; row++) {
          for (var column = 0; column + 1 < columns; column++) {
            final corner = row * columns + column;
            final depth = projected.cellDepth(corner, columns);
            if (depth == null) continue;
            if (covering case (hit: _, depth: final front)
                when front <= depth) {
              continue;
            }
            final corners = _cellCorners(corner, columns);
            final path = Path()
              ..addPolygon(
                  [for (final i in corners) projected.pixelAt(i)], true);
            if (!path.contains(position)) continue;
            // The corner of the cell closest to the position.
            final closest = corners.reduce(
              (a, b) => (projected.pixelAt(a) - position).distance <=
                      (projected.pixelAt(b) - position).distance
                  ? a
                  : b,
            );
            cover(
              ChartHit(
                mark: mark,
                index: closest,
                x: mark.xAt(closest % columns),
                y: mark.yAt(closest ~/ columns),
                z: values[closest],
              ),
              depth,
            );
          }
        }
    }
  }
  return switch ((covering, near)) {
    (final covering?, final near?) when near.depth < covering.depth => near.hit,
    (final covering?, _) => covering.hit,
    (null, final near?) => near.hit,
    (null, null) => null,
  };
}
