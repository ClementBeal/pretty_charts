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
/// pixels long, and the cells of a surface that share their place on screen
/// with another mark into cells as small, so that a line going through a
/// surface disappears about where it goes under. A point is drawn whole, in
/// front of or behind what it touches.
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
        _ => _Projected.of(mark, coord, plotArea),
      },
  ];

  // The items of every mark, as (mark, item, depth), sorted from the
  // farthest.
  final items = <_Item>[];
  for (var m = 0; m < marks.length; m++) {
    final mark = projected[m];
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
      case final SurfaceMark surface:
        final columns = surface.columns;
        void addCell(int m, int corner, int columns) {
          if (projected[m].cellDepth(corner, columns) case final depth?) {
            items.add(_Item(m, corner, depth));
          }
        }

        // Alone, a surface needs no smaller cells: they would only slow it
        // down.
        final others = marks.length > 1 && coord is Coord3D
            ? _Occupied(projected.take(marks.length).where((p) => p != mark))
            : null;
        for (var row = 0; row + 1 < surface.rows; row++) {
          for (var column = 0; column + 1 < columns; column++) {
            final corner = row * columns + column;
            final corners = _cellCorners(corner, columns);
            final step = others != null && others.meets(mark, corners)
                ? mark.stepToCut(corners)
                : 1;
            if (step == 1) {
              addCell(m, corner, columns);
              continue;
            }
            projected.add(
              _Projected.of(
                _cutCell(surface, corners, step),
                coord,
                plotArea,
                meshStep: step,
              ),
            );
            for (var y = 0; y < step; y++) {
              for (var x = 0; x < step; x++) {
                addCell(
                  projected.length - 1,
                  y * (step + 1) + x,
                  step + 1,
                );
              }
            }
          }
        }
    }
  }
  // Without depths, the order of the marks: stable, by mark then item.
  if (coord is Coord3D) {
    items.sort((a, b) => b.depth.compareTo(a.depth));
  }

  // Consecutive items of the same mark are drawn in one call, and so are
  // consecutive cells, whatever their surface.
  final triangles = _Triangles(canvas);
  var start = 0;
  while (start < items.length) {
    var end = start + 1;
    while (end < items.length && items[end].mark == items[start].mark) {
      end++;
    }
    final mark = projected[items[start].mark];
    if (mark.mark is! SurfaceMark) triangles.draw();
    mark.paint(canvas, triangles, items, start, end);
    start = end;
  }
  triangles.draw();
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

/// A cell is cut no further along each side: zoomed in, its pieces may look
/// larger than [_cellLength].
const _maxStep = 32;

/// The cell of [surface] with [corners], cut into [step] × [step] smaller
/// ones, their heights and colors blending between its corners.
SurfaceMark _cutCell(SurfaceMark surface, List<int> corners, int step) {
  // In the order of a grid: the corners go around the cell.
  final (a, b, c, d) = (corners[0], corners[1], corners[3], corners[2]);
  final side = step + 1;
  Float64List blend(double Function(int index) of) {
    final (atA, atB, atC, atD) = (of(a), of(b), of(c), of(d));
    return Float64List.fromList([
      for (var row = 0; row < side; row++)
        for (var column = 0; column < side; column++)
          _between(
            _between(atA, atB, column / step),
            _between(atC, atD, column / step),
            row / step,
          ),
    ]);
  }

  final colors = surface.colors;
  return SurfaceMark(
    key: surface.key,
    values: blend((i) => surface.values[i]),
    columns: side,
    x: surface.x,
    y: surface.y,
    xs: blend(surface.xAt),
    ys: blend(surface.yAt),
    colors: [
      for (var row = 0; row < side; row++)
        for (var column = 0; column < side; column++)
          Color.lerp(
            Color.lerp(colors[a], colors[b], column / step),
            Color.lerp(colors[c], colors[d], column / step),
            row / step,
          )!,
    ],
    meshColor: surface.meshColor,
    meshWidth: surface.meshWidth,
    levels: surface.levels,
    levelColor: surface.levelColor,
    levelWidth: surface.levelWidth,
    opacity: surface.opacity,
  );
}

double _between(double start, double end, double fraction) =>
    start + (end - start) * fraction;

/// An item of a mark, drawn at [depth]: a point, the segment from point
/// [index] to the next one, or the cell of a surface whose bottom left
/// corner is point [index].
final class _Item {
  const _Item(this.mark, this.index, this.depth);

  final int mark;
  final int index;
  final double depth;
}

/// Where some marks are on screen, by squares of [_side] pixels.
final class _Occupied {
  _Occupied(Iterable<_Projected> marks) {
    for (final projected in marks) {
      final margin = switch (projected.mark) {
        Points3DMark(:final radius) => radius,
        // The pieces of a line are short: their ends tell where they are.
        Path3DMark(:final strokeWidth) => strokeWidth / 2 + _pieceLength,
        SurfaceMark() => _cellLength,
      };
      for (var i = 0; i < projected.count; i++) {
        if (!projected.isFinite(i)) continue;
        final around = Rect.fromCircle(
          center: projected.pixelAt(i),
          radius: margin,
        );
        _bounds = _bounds?.expandToInclude(around) ?? around;
        _eachSquare(around, (square) {
          _squares.add(square);
          return false;
        });
      }
      if (projected.mark is SurfaceMark) _everywhere = true;
    }
  }

  static const _side = 16.0;

  final _squares = <(int, int)>{};

  /// Around all of them.
  Rect? _bounds;

  /// Another surface covers more than its points.
  var _everywhere = false;

  /// Whether one of the marks may be where the cell of [surface] with
  /// [corners] is.
  bool meets(_Projected surface, List<int> corners) {
    if (_everywhere) return true;
    final cell = surface.boundsOf(corners);
    final bounds = _bounds;
    // Zoomed in, a cell reaches far beyond the squares to look at.
    return bounds != null &&
        cell.isFinite &&
        cell.overlaps(bounds) &&
        _eachSquare(cell.intersect(bounds), _squares.contains);
  }

  /// Whether [test] is true for one of the squares that [area] touches.
  static bool _eachSquare(Rect area, bool Function((int, int)) test) {
    for (var x = (area.left / _side).floor(); x * _side <= area.right; x++) {
      for (var y = (area.top / _side).floor(); y * _side <= area.bottom; y++) {
        if (test((x, y))) return true;
      }
    }
    return false;
  }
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

  /// How many pieces to cut each side of the cell with [corners] into, for
  /// none to look larger than [_cellLength].
  int stepToCut(List<int> corners) {
    var longest = 0.0;
    for (var side = 0; side < 4; side++) {
      final (from, to) = (corners[side], corners[(side + 1) % 4]);
      if (!isFinite(from) || !isFinite(to)) return 1;
      longest = math.max(longest, (pixelAt(to) - pixelAt(from)).distance);
    }
    return (longest / _cellLength).ceil().clamp(1, _maxStep);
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

  bool _same(int a, int b) =>
      pixels[a * 2] == pixels[b * 2] &&
      pixels[a * 2 + 1] == pixels[b * 2 + 1] &&
      depths[a] == depths[b];

  Offset pixelAt(int index) => Offset(pixels[index * 2], pixels[index * 2 + 1]);

  /// The rectangle around [corners].
  Rect boundsOf(List<int> corners) {
    var (left, right) = (double.infinity, double.negativeInfinity);
    var (top, bottom) = (double.infinity, double.negativeInfinity);
    for (final i in corners) {
      final (x, y) = (pixels[i * 2], pixels[i * 2 + 1]);
      left = math.min(left, x);
      right = math.max(right, x);
      top = math.min(top, y);
      bottom = math.max(bottom, y);
    }
    return Rect.fromLTRB(left, top, right, bottom);
  }

  /// The average depth of the cell whose bottom left corner is [corner], or
  /// null when one of its corners has no value or no place, or when its rows
  /// repeat their point: it has no surface.
  double? cellDepth(int corner, int columns) {
    if (_same(corner, corner + 1) &&
        _same(corner + columns, corner + columns + 1)) {
      return null;
    }
    var depth = 0.0;
    for (final i in _cellCorners(corner, columns)) {
      if (!isFinite(i)) return null;
      depth += depths[i];
    }
    return depth / 4;
  }

  /// The cells of a surface go into [triangles], for the caller to draw.
  void paint(
    Canvas canvas,
    _Triangles triangles,
    List<_Item> items,
    int start,
    int end,
  ) {
    final opacity = mark.opacity.clamp(0.0, 1.0);
    if (opacity == 0) return;
    switch (mark) {
      case final Points3DMark points:
        _paintPoints(canvas, points, items, start, end, opacity);
      case final Path3DMark path:
        _paintSegments(canvas, path, items, start, end, opacity);
      case final SurfaceMark surface:
        _addCells(triangles, surface, items, start, end, opacity);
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
  /// The lines of its levels and of its mesh come after each cell, before the
  /// next one: a cell in front hides those of the cells behind.
  void _addCells(
    _Triangles triangles,
    SurfaceMark mark,
    List<_Item> items,
    int start,
    int end,
    double opacity,
  ) {
    final columns = mark.columns;
    final meshColor = switch (mark.meshColor) {
      final color? when mark.meshWidth > 0 => _faded(color, opacity).toARGB32(),
      _ => null,
    };
    final levelColor = _faded(mark.levelColor, opacity).toARGB32();
    for (var k = start; k < end; k++) {
      final corner = items[k].index;
      final corners = _cellCorners(corner, columns);
      final shade = _shade(corners);
      var (middleX, middleY) = (0.0, 0.0);
      for (final i in corners) {
        middleX += pixels[i * 2] / 4;
        middleY += pixels[i * 2 + 1] / 4;
      }
      final middleColor = _mean(
        _argb[corners[0]],
        _argb[corners[1]],
        _argb[corners[2]],
        _argb[corners[3]],
      );
      triangles.reserve(5);
      final middle = triangles.addVertex(
        middleX,
        middleY,
        _lit(middleColor, shade, opacity),
      );
      for (var side = 0; side < 4; side++) {
        final i = corners[side];
        triangles
          ..addVertex(
            pixels[i * 2],
            pixels[i * 2 + 1],
            _lit(_argb[i], shade, opacity),
          )
          ..addTriangle(middle, middle + 1 + side, middle + 1 + (side + 1) % 4);
      }
      if (meshColor != null) {
        _addMeshLines(triangles, corner, corners, mark, meshColor);
      }
      if (mark.levels.isNotEmpty) {
        _addLevelLines(
          triangles,
          mark,
          corners,
          (x: middleX, y: middleY),
          levelColor,
        );
      }
    }
  }

  /// The colors of the points of a surface.
  late final Int32List _argb = Int32List.fromList([
    for (final color in (mark as SurfaceMark).colors) color.toARGB32(),
  ]);

  /// Where the levels of [mark] cross the cell with [corners].
  ///
  /// Within each of the four triangles of the cell, the height changes
  /// linearly: a level crosses it along a straight segment.
  void _addLevelLines(
    _Triangles triangles,
    SurfaceMark mark,
    List<int> corners,
    ({double x, double y}) middle,
    int color,
  ) {
    final values = [for (final i in corners) mark.values[i]];
    final low = values.reduce(math.min);
    final high = values.reduce(math.max);
    final middleValue = values.reduce((a, b) => a + b) / 4;
    for (final level in mark.levels) {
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
        if (crossings case [final x0, final y0, final x1, final y1]) {
          triangles.addLine(x0, y0, x1, y1, mark.levelWidth, color);
        }
      }
    }
  }

  /// The edges of the cell whose bottom left corner is [corner] that lie on
  /// the rows and columns of the grid the surface was given.
  void _addMeshLines(
    _Triangles triangles,
    int corner,
    List<int> corners,
    SurfaceMark mark,
    int color,
  ) {
    final (row, column) = (corner ~/ mark.columns, corner % mark.columns);
    for (var side = 0; side < 4; side++) {
      // Bottom, right, top, left.
      final line = switch (side) {
        0 => row,
        1 => column + 1,
        2 => row + 1,
        _ => column,
      };
      if (line % meshStep != 0) continue;
      final (from, to) = (corners[side], corners[(side + 1) % 4]);
      triangles.addLine(
        pixels[from * 2],
        pixels[from * 2 + 1],
        pixels[to * 2],
        pixels[to * 2 + 1],
        mark.meshWidth,
        color,
      );
    }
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

/// [argb] lit by [shade], lighter facing the light and darker away from it,
/// then faded.
int _lit(int argb, double shade, double opacity) {
  final toWhite = shade >= 0;
  final amount = toWhite ? shade * 0.8 : -shade * 0.6;
  int blend(int shift, int target) {
    final channel = (argb >> shift) & 0xFF;
    return (channel + (target - channel) * amount).round();
  }

  final target = toWhite ? 0xFF : 0;
  return ((blend(24, 0xFF) * opacity).round() << 24) |
      (blend(16, target) << 16) |
      (blend(8, target) << 8) |
      blend(0, target);
}

/// The mean of four colors.
int _mean(int a, int b, int c, int d) {
  int channel(int shift) =>
      ((((a >> shift) & 0xFF) +
              ((b >> shift) & 0xFF) +
              ((c >> shift) & 0xFF) +
              ((d >> shift) & 0xFF) +
              2) >>
          2) <<
      shift;
  return channel(24) | channel(16) | channel(8) | channel(0);
}

/// Triangles, and lines made of triangles, drawn over each other in the order
/// they are added, in as few calls as possible: a surface has thousands.
final class _Triangles {
  _Triangles(this._canvas);

  final Canvas _canvas;

  /// As many as 16-bit indices reach.
  static const _maxVertices = 65536;

  var _positions = Float32List(1024);
  var _colors = Int32List(512);
  var _indices = Uint16List(1024);
  var _vertexCount = 0;
  var _indexCount = 0;

  /// Makes room for [count] vertices drawn in the same call.
  void reserve(int count) {
    if (_vertexCount + count > _maxVertices) draw();
    if (_vertexCount + count > _colors.length) {
      _colors = Int32List(_colors.length * 2)..setAll(0, _colors);
      _positions = Float32List(_positions.length * 2)..setAll(0, _positions);
    }
  }

  /// Its index, for [addTriangle].
  int addVertex(double x, double y, int color) {
    _positions
      ..[_vertexCount * 2] = x
      ..[_vertexCount * 2 + 1] = y;
    _colors[_vertexCount] = color;
    return _vertexCount++;
  }

  void addTriangle(int a, int b, int c) {
    if (_indexCount + 3 > _indices.length) {
      _indices = Uint16List(_indices.length * 2)..setAll(0, _indices);
    }
    _indices
      ..[_indexCount] = a
      ..[_indexCount + 1] = b
      ..[_indexCount + 2] = c;
    _indexCount += 3;
  }

  /// A line [width] pixels wide, that fades out over a pixel along its sides:
  /// the edges of triangles may not be smoothed.
  void addLine(
    double x0,
    double y0,
    double x1,
    double y1,
    double width,
    int color,
  ) {
    final (dx, dy) = (x1 - x0, y1 - y0);
    final length = math.sqrt(dx * dx + dy * dy);
    if (length == 0) return;
    final (acrossX, acrossY) = (-dy / length, dx / length);
    final solid = math.max(0.0, (width - 1) / 2);
    final faded = (width + 1) / 2;
    // Thinner than the pixel it fades over, it is as much lighter.
    final alpha = ((color >> 24) & 0xFF) * width / (solid + faded);
    final rgb = color & 0xFFFFFF;
    final inside = (math.min(255, alpha.round()) << 24) | rgb;
    reserve(8);
    final first = _vertexCount;
    void addSide(double offset, int color) {
      final (shiftX, shiftY) = (acrossX * offset, acrossY * offset);
      addVertex(x0 + shiftX, y0 + shiftY, color);
      addVertex(x1 + shiftX, y1 + shiftY, color);
    }

    addSide(-faded, rgb);
    addSide(-solid, inside);
    addSide(solid, inside);
    addSide(faded, rgb);
    for (var strip = first; strip < first + 6; strip += 2) {
      if (solid == 0 && strip == first + 2) continue;
      addTriangle(strip, strip + 1, strip + 2);
      addTriangle(strip + 1, strip + 2, strip + 3);
    }
  }

  void draw() {
    if (_indexCount == 0) return;
    final vertices = Vertices.raw(
      VertexMode.triangles,
      Float32List.sublistView(_positions, 0, _vertexCount * 2),
      colors: Int32List.sublistView(_colors, 0, _vertexCount),
      indices: Uint16List.sublistView(_indices, 0, _indexCount),
    );
    _canvas.drawVertices(vertices, BlendMode.dst, Paint());
    vertices.dispose();
    _vertexCount = 0;
    _indexCount = 0;
  }
}

Color _faded(Color color, double opacity) =>
    opacity >= 1 ? color : color.withValues(alpha: color.a * opacity);

/// The corners of the cell whose bottom left corner is [corner], around it:
/// bottom left, bottom right, top right, top left.
List<int> _cellCorners(int corner, int columns) =>
    [corner, corner + 1, corner + columns + 1, corner + columns];

/// The x, y and z of each point of the grid of [mark], interleaved.
Float64List _surfacePoints(SurfaceMark mark) {
  final points = Float64List(mark.values.length * 3);
  for (var i = 0; i < mark.values.length; i++) {
    points[i * 3] = mark.xAt(i);
    points[i * 3 + 1] = mark.yAt(i);
    points[i * 3 + 2] = mark.values[i];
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
            final bounds = projected.boundsOf(corners);
            if (position.dx < bounds.left ||
                position.dx > bounds.right ||
                position.dy < bounds.top ||
                position.dy > bounds.bottom) {
              continue;
            }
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
                x: mark.xAt(closest),
                y: mark.yAt(closest),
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
