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
/// pixels long, and surfaces crossed by other marks into cells as small, so
/// that a line going through a surface disappears about where it goes under.
/// A point is drawn whole, in front of or behind what it touches.
void paint3DMarks(
  Canvas canvas,
  List<Mark3D> marks,
  Coord coord,
  Rect plotArea,
) {
  if (marks.isEmpty) return;
  if (coord is Coord3D) {
    // On the walls, behind all the data.
    for (final mark in marks) {
      _paintShadows(canvas, mark, coord, plotArea);
    }
  }
  final projected = [
    for (final mark in marks)
      switch ((mark, coord)) {
        (final Path3DMark line, final Coord3D coord) => _Projected.of(
            _cutIntoPieces(line, coord, plotArea),
            coord,
            plotArea,
          ),
        // Alone, a surface needs no smaller cells: they would only slow it
        // down.
        (final SurfaceMark surface, final Coord3D coord)
            when marks.length > 1 =>
          _Projected.refined(surface, coord, plotArea),
        _ => _Projected.of(mark, coord, plotArea),
      },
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

/// The shadows of [mark] on the three walls behind the data, when it casts
/// any: each point seen on each wall, where it is along the two other axes.
void _paintShadows(Canvas canvas, Mark3D mark, Coord3D coord, Rect plotArea) {
  final (coordinates, isLine) = switch (mark) {
    Points3DMark(shadows: true, :final positions) => (positions, false),
    Path3DMark(shadows: true, :final points) => (points, true),
    _ => (null, false),
  };
  if (coordinates == null || mark.opacity <= 0) return;
  final color = _faded(colorOf(mark), mark.opacity * _shadowOpacity);
  final paint = Paint()
    ..color = color
    ..strokeCap = StrokeCap.round
    ..strokeWidth = switch (mark) {
      Points3DMark(:final radius) => radius * 2,
      Path3DMark(:final strokeWidth) => strokeWidth,
      SurfaceMark() => 0,
    };
  final count = coordinates.length ~/ 3;
  for (var axis = 0; axis < 3; axis++) {
    final wall = coord.wallBehind(axis);
    final pixels = Float32List(count * 2);
    for (var i = 0; i < count; i++) {
      final point = [
        coordinates[i * 3],
        coordinates[i * 3 + 1],
        coordinates[i * 3 + 2],
      ]..[axis] = wall;
      final pixel =
          coord.project3D(point[0], point[1], point[2], plotArea).pixel;
      pixels[i * 2] = pixel.dx;
      pixels[i * 2 + 1] = pixel.dy;
    }
    if (!isLine) {
      canvas.drawRawPoints(PointMode.points, pixels, paint);
      continue;
    }
    final path = Path();
    var drawing = false;
    for (var i = 0; i < count; i++) {
      final (x, y) = (pixels[i * 2], pixels[i * 2 + 1]);
      if (!x.isFinite || !y.isFinite) {
        drawing = false;
      } else if (drawing) {
        path.lineTo(x, y);
      } else {
        path.moveTo(x, y);
        drawing = true;
      }
    }
    canvas.drawPath(
      path,
      paint
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round,
    );
  }
}

/// How much a shadow shows, compared to what casts it.
const _shadowOpacity = 0.25;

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

/// In pixels: the largest a cell of a surface may look when other marks
/// cross it.
const _cellLength = 8.0;

/// Cutting the cells of a surface goes no further: zoomed in, the cells may
/// look larger than [_cellLength].
const _maxCells = 40000;

/// [surface] with each of its cells cut into [step] × [step] smaller ones,
/// their heights and colors blending between its corners.
SurfaceMark _refine(SurfaceMark surface, int step) {
  final (columns, rows) = (surface.columns, surface.rows);
  final refinedColumns = (columns - 1) * step + 1;
  final refinedRows = (rows - 1) * step + 1;
  final values = Float64List(refinedColumns * refinedRows);
  final colors = List.filled(refinedColumns * refinedRows, surface.colors[0]);
  for (var row = 0; row < refinedRows; row++) {
    final baseRow = math.min(row ~/ step, rows - 2);
    final rowFraction = (row - baseRow * step) / step;
    for (var column = 0; column < refinedColumns; column++) {
      final baseColumn = math.min(column ~/ step, columns - 2);
      final columnFraction = (column - baseColumn * step) / step;
      final corner = baseRow * columns + baseColumn;
      final (a, b, c, d) =
          (corner, corner + 1, corner + columns, corner + columns + 1);
      final i = row * refinedColumns + column;
      final (va, vb, vc, vd) = (
        surface.values[a],
        surface.values[b],
        surface.values[c],
        surface.values[d],
      );
      final bottom = va + (vb - va) * columnFraction;
      final top = vc + (vd - vc) * columnFraction;
      values[i] = bottom + (top - bottom) * rowFraction;
      colors[i] = Color.lerp(
        Color.lerp(surface.colors[a], surface.colors[b], columnFraction),
        Color.lerp(surface.colors[c], surface.colors[d], columnFraction),
        rowFraction,
      )!;
    }
  }
  return SurfaceMark(
    key: surface.key,
    values: values,
    columns: refinedColumns,
    x: surface.x,
    y: surface.y,
    colors: colors,
    meshColor: surface.meshColor,
    meshWidth: surface.meshWidth,
    levels: surface.levels,
    levelColor: surface.levelColor,
    levelWidth: surface.levelWidth,
    opacity: surface.opacity,
  );
}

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
  _Projected(this.mark, this.pixels, this.depths, {this.meshStep = 1});

  factory _Projected.of(
    Mark3D mark,
    Coord coord,
    Rect plotArea, {
    int meshStep = 1,
  }) {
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
    return _Projected(mark, pixels, depths, meshStep: meshStep);
  }

  /// [surface] with its cells cut until none looks larger than
  /// [_cellLength] on screen, or there are [_maxCells].
  factory _Projected.refined(
    SurfaceMark surface,
    Coord3D coord,
    Rect plotArea,
  ) {
    final projected = _Projected.of(surface, coord, plotArea);
    final columns = surface.columns;
    final cells = (columns - 1) * (surface.rows - 1);
    if (cells <= 0) return projected;
    var largest = 0.0;
    for (var i = 0; i < projected.count; i++) {
      if (!projected.isFinite(i)) continue;
      // Its edges to the next point along the row and along the column.
      for (final next in [i + 1, i + columns]) {
        if (next >= projected.count ||
            (next == i + 1 && next % columns == 0) ||
            !projected.isFinite(next)) {
          continue;
        }
        final edge = (projected.pixelAt(next) - projected.pixelAt(i)).distance;
        largest = math.max(largest, edge);
      }
    }
    final step = math.min(
      (largest / _cellLength).ceil(),
      math.sqrt(_maxCells / cells).floor(),
    );
    if (step <= 1) return projected;
    return _Projected.of(
      _refine(surface, step),
      coord,
      plotArea,
      meshStep: step,
    );
  }

  final Mark3D mark;

  /// `x0, y0, x1, y1, …`, in pixels.
  final Float32List pixels;
  final Float64List depths;

  /// For a surface whose cells were cut, how many of its cells make a cell
  /// of the grid it was given: its mesh goes along those only.
  final int meshStep;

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

  /// The cells of [mark], each as four triangles around its middle, whose
  /// height and color are the mean of its corners, as in a contour plot.
  ///
  /// The lines of its levels and of its mesh are drawn over each cell, before
  /// the next one: a cell in front hides those of the cells behind.
  void _paintCells(
    Canvas canvas,
    SurfaceMark mark,
    List<_Item> items,
    int start,
    int end,
    double opacity,
  ) {
    final columns = mark.columns;
    final withMesh = mark.meshColor != null && mark.meshWidth > 0;
    final linePaint = Paint()
      ..strokeCap = StrokeCap.round
      ..strokeWidth = mark.levelWidth
      ..color = _faded(mark.levelColor, opacity);
    final meshPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = mark.meshWidth
      ..color = _faded(mark.meshColor ?? const Color(0x00000000), opacity);

    // The triangles not drawn yet: those of the cells since the last lines.
    final positions = Float32List((end - start) * 24);
    final colors = Int32List((end - start) * 12);
    var (drawn, written) = (0, 0);
    void drawTriangles() {
      if (written == drawn) return;
      canvas.drawVertices(
        Vertices.raw(
          VertexMode.triangles,
          Float32List.sublistView(positions, drawn * 2, written * 2),
          colors: Int32List.sublistView(colors, drawn, written),
        ),
        BlendMode.dst,
        Paint(),
      );
      drawn = written;
    }

    for (var k = start; k < end; k++) {
      final corner = items[k].index;
      final corners = _cellCorners(corner, columns);
      final shade = _shade(corners);
      final middle = (
        x: (pixels[corners[0] * 2] +
                pixels[corners[1] * 2] +
                pixels[corners[2] * 2] +
                pixels[corners[3] * 2]) /
            4,
        y: (pixels[corners[0] * 2 + 1] +
                pixels[corners[1] * 2 + 1] +
                pixels[corners[2] * 2 + 1] +
                pixels[corners[3] * 2 + 1]) /
            4,
      );
      final middleColor = Color.lerp(
        Color.lerp(mark.colors[corners[0]], mark.colors[corners[2]], 0.5),
        Color.lerp(mark.colors[corners[1]], mark.colors[corners[3]], 0.5),
        0.5,
      )!;
      int colorAt(Color color) =>
          _faded(_shaded(color, shade), opacity).toARGB32();
      for (var side = 0; side < 4; side++) {
        final (from, to) = (corners[side], corners[(side + 1) % 4]);
        positions
          ..[written * 2] = pixels[from * 2]
          ..[written * 2 + 1] = pixels[from * 2 + 1]
          ..[written * 2 + 2] = pixels[to * 2]
          ..[written * 2 + 3] = pixels[to * 2 + 1]
          ..[written * 2 + 4] = middle.x
          ..[written * 2 + 5] = middle.y;
        colors
          ..[written] = colorAt(mark.colors[from])
          ..[written + 1] = colorAt(mark.colors[to])
          ..[written + 2] = colorAt(middleColor);
        written += 3;
      }

      final levelLines = _levelLines(mark, corners, middle);
      final meshLines = withMesh ? _meshLines(corner, columns) : null;
      if (levelLines == null && meshLines == null) continue;
      drawTriangles();
      if (meshLines != null) canvas.drawPath(meshLines, meshPaint);
      if (levelLines != null) {
        canvas.drawRawPoints(PointMode.lines, levelLines, linePaint);
      }
    }
    drawTriangles();
  }

  /// Where the levels of [mark] cross the cell with [corners], as segments:
  /// `x0, y0, x1, y1` for each, in pixels. Null when none does.
  ///
  /// Within each of the four triangles of the cell, the height changes
  /// linearly: a level crosses it along a straight segment.
  Float32List? _levelLines(
    SurfaceMark mark,
    List<int> corners,
    ({double x, double y}) middle,
  ) {
    final levels = mark.levels;
    if (levels.isEmpty) return null;
    final values = [for (final i in corners) mark.values[i]];
    final low = values.reduce(math.min);
    final high = values.reduce(math.max);
    final middleValue = values.reduce((a, b) => a + b) / 4;
    List<double>? segments;
    for (final level in levels) {
      if (level < low || level > high) continue;
      for (var side = 0; side < 4; side++) {
        final (from, to) = (corners[side], corners[(side + 1) % 4]);
        // The triangle's corners: two of the cell, and its middle.
        final triangle = [
          (x: pixels[from * 2], y: pixels[from * 2 + 1], value: values[side]),
          (
            x: pixels[to * 2],
            y: pixels[to * 2 + 1],
            value: values[(side + 1) % 4],
          ),
          (x: middle.x, y: middle.y, value: middleValue),
        ];
        final crossings = <double>[];
        for (var e = 0; e < 3; e++) {
          final (a, b) = (triangle[e], triangle[(e + 1) % 3]);
          if ((a.value < level) == (b.value < level)) continue;
          final t = (level - a.value) / (b.value - a.value);
          crossings
            ..add(a.x + (b.x - a.x) * t)
            ..add(a.y + (b.y - a.y) * t);
        }
        if (crossings.length == 4) (segments ??= []).addAll(crossings);
      }
    }
    return segments == null ? null : Float32List.fromList(segments);
  }

  /// The edges of the cell whose bottom left corner is [corner] that lie on
  /// the rows and columns of the grid the surface was given, or null when
  /// none does.
  Path? _meshLines(int corner, int columns) {
    final (row, column) = (corner ~/ columns, corner % columns);
    final corners = _cellCorners(corner, columns);
    final step = meshStep;
    // Bottom, right, top, left: each edge, and whether it is on the mesh.
    final onMesh = [
      row % step == 0,
      (column + 1) % step == 0,
      (row + 1) % step == 0,
      column % step == 0,
    ];
    if (!onMesh.contains(true)) return null;
    final path = Path();
    for (var side = 0; side < 4; side++) {
      if (!onMesh[side]) continue;
      final (from, to) = (corners[side], corners[(side + 1) % 4]);
      path
        ..moveTo(pixels[from * 2], pixels[from * 2 + 1])
        ..lineTo(pixels[to * 2], pixels[to * 2 + 1]);
    }
    return path;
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
