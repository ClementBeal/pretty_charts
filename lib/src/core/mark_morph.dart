import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';
import 'marks_transition.dart' show densify;

/// The start and end of a morph between marks that cannot simply be
/// interpolated: as [ShapesMark]s with the same shapes, each with the same
/// number of points, so that every point moves somewhere.
typedef ShapesMorph = (ShapesMark, ShapesMark);

/// [from] turning into [to], two marks of different kinds, or with different
/// numbers of items.
///
/// Items are matched along x. A line is cut into as many pieces as the other
/// mark has points or bars, each piece turning into one of them: a line
/// becoming bars breaks up, each piece flattening at the top of its bar as
/// its bottom drops to the bottom of the bar. Between points and bars, each
/// item turns into the item at the same rank along x, several of them
/// merging when there are fewer on the other side.
ShapesMorph morphMarks(Mark from, Mark to) {
  if (from is PathMark && to is PathMark) {
    // Two lines: one piece each.
    return _morphPairs(from, to, [
      (
        _Item.line(from.points, stroke: from.strokeWidth),
        _Item.line(to.points, stroke: to.strokeWidth),
      ),
    ]);
  }
  if (from is PathMark) {
    final items = _itemsOf(to);
    if (items.isEmpty) return collapseMark(from);
    final pieces = _cut(from, items);
    return _morphPairs(from, to, [
      for (var i = 0; i < items.length; i++) (pieces[i], items[i]),
    ]);
  }
  if (to is PathMark) {
    final (start, end) = morphMarks(to, from);
    return (_reversed(end, from.key), _reversed(start, to.key));
  }

  final (fromItems, toItems) = (_itemsOf(from), _itemsOf(to));
  if (fromItems.isEmpty) {
    final (start, end) = collapseMark(to);
    return (end, start);
  }
  if (toItems.isEmpty) return collapseMark(from);
  // Each item of the longer side goes to the item at the same rank on the
  // shorter one.
  final pairs = fromItems.length >= toItems.length
      ? [
          for (final (i, item) in fromItems.indexed)
            (item, toItems[i * toItems.length ~/ fromItems.length]),
        ]
      : [
          for (final (j, item) in toItems.indexed)
            (fromItems[j * fromItems.length ~/ toItems.length], item),
        ];
  return _morphPairs(from, to, pairs);
}

/// [mark] disappearing into [into]: each of its items, or each piece of a
/// line, slides to the top of the item of [into] closest along x, shrinking
/// to nothing, as its color turns into that of [into]. Read backwards, [mark]
/// comes out of [into].
ShapesMorph absorbMark(Mark mark, Mark into) {
  final targets = _itemsOf(into);
  if (targets.isEmpty) return collapseMark(mark);
  final sources = switch (mark) {
    final PathMark line => _cut(line, targets),
    _ => _itemsOf(mark),
  };
  final pairs = [
    for (final source in sources)
      if (_closest(targets, source.x) case final target)
        (source, _Item.point(target.anchor, color: target.color)),
  ];
  final (start, end) = _morphPairs(mark, into, pairs);
  return (start, _reversed(end, mark.key));
}

/// [mark] disappearing where it is: points shrink, bars drop to their
/// bottom, a line thins out. Read backwards, [mark] grows out of nothing.
ShapesMorph collapseMark(Mark mark) {
  final items = switch (mark) {
    PathMark(:final points, :final strokeWidth) when points.length >= 2 => [
        _Item.line(points, stroke: strokeWidth),
      ],
    PathMark() => <_Item>[],
    _ => _itemsOf(mark),
  };
  final start = _shapesOf(mark, items);
  return (
    start,
    ShapesMark(
      key: mark.key,
      shapes: [
        for (final item in items)
          _ring(
            [for (final point in item.bottom.reversed) point],
            item.bottom,
          ),
      ],
      color: start.color,
      strokeWidths: Float64List(items.length),
      colors: start.colors,
    ),
  );
}

/// One item of a mark as a shape: its [top] from left to right, its [bottom]
/// from right to left, its outline [stroke] pixels thick, in its own [color]
/// or, when null, that of its mark. Its [x] places it along the x axis, its
/// [anchor] is where it is absorbed.
final class _Item {
  _Item(this.top, this.bottom, {this.stroke = 0, this.color})
      : x = top.fold(0.0, (sum, point) => sum + point.dx) / top.length,
        anchor = top.length.isOdd
            ? top[top.length ~/ 2]
            : (top[top.length ~/ 2 - 1] + top[top.length ~/ 2]) / 2;

  /// A point: a shape with no size, drawn as a disc [stroke] pixels wide.
  _Item.point(Offset point, {double stroke = 0, Color? color})
      : this([point], [point], stroke: stroke, color: color);

  /// A bar from its two opposite corners.
  _Item.bar(
    double left,
    double bottom,
    double right,
    double top, {
    Color? color,
  }) : this(
          [Offset(left, top), Offset(right, top)],
          [Offset(right, bottom), Offset(left, bottom)],
          color: color,
        );

  /// A line, or a piece of one, of at least one point: a shape with no area,
  /// its bottom going back along its top.
  _Item.line(Float64List points, {required double stroke})
      : this(
          _offsets(points),
          _offsets(points).reversed.toList(),
          stroke: stroke,
        );

  final List<Offset> top;
  final List<Offset> bottom;
  final double stroke;
  final Color? color;
  final double x;
  final Offset anchor;
}

List<Offset> _offsets(Float64List points) => [
      for (var i = 0; i + 1 < points.length; i += 2)
        Offset(points[i], points[i + 1]),
    ];

/// The points or bars of [mark], or the shapes it is morphing through,
/// ordered along x.
List<_Item> _itemsOf(Mark mark) {
  final items = switch (mark) {
    PointsMark(:final positions) => [
        for (var i = 0; i + 1 < positions.length; i += 2)
          _Item.point(
            Offset(positions[i], positions[i + 1]),
            stroke: mark.radiusAt(i ~/ 2) * 2,
          ),
      ],
    RectsMark(:final corners) => [
        for (var i = 0; i + 3 < corners.length; i += 4)
          _Item.bar(
            corners[i],
            corners[i + 1],
            corners[i + 2],
            corners[i + 3],
            color: mark.colors?[i ~/ 4],
          ),
      ],
    ShapesMark(:final shapes, :final strokeWidths) => [
        for (final (i, shape) in shapes.indexed)
          if (_offsets(shape) case final ring when ring.length >= 2)
            _Item(
              ring.sublist(0, ring.length ~/ 2),
              ring.sublist(ring.length ~/ 2),
              stroke: strokeWidths[i],
              color: mark.colors?[i],
            ),
      ],
    // Its points, to be absorbed by.
    PathMark(:final points, :final strokeWidth) => [
        for (final point in _offsets(points))
          _Item.point(point, stroke: strokeWidth),
      ],
    // Texts, contours and 3D marks never morph into other marks: see
    // MarksTransition.
    TextMark() || ContourMark() || Mark3D() => <_Item>[],
  };
  return items..sort((a, b) => a.x.compareTo(b.x));
}

/// [path] cut into one piece per item of [items] (ordered along x): at the
/// middle between two items along x when the line goes from left to right,
/// in pieces of as many points otherwise.
List<_Item> _cut(PathMark path, List<_Item> items) {
  final line = _offsets(path.points);
  final stroke = path.strokeWidth;
  if (line.isEmpty) {
    return [for (final _ in items) _Item.point(Offset.zero, stroke: stroke)];
  }
  final increasing = [
    for (var i = 1; i < line.length; i++) line[i].dx >= line[i - 1].dx,
  ].every((increases) => increases);
  final pieces = <List<Offset>>[];

  if (increasing) {
    final cuts = [
      for (var j = 1; j < items.length; j++) (items[j - 1].x + items[j].x) / 2,
    ];
    var piece = [line.first];
    var cut = 0;
    for (var i = 1; i < line.length; i++) {
      final (start, end) = (line[i - 1], line[i]);
      while (cut < cuts.length && end.dx > cuts[cut]) {
        final along = end.dx == start.dx
            ? 0.0
            : ((cuts[cut] - start.dx) / (end.dx - start.dx)).clamp(0.0, 1.0);
        final crossing = Offset.lerp(start, end, along)!;
        // A cut on a point of the line: that point ends the piece.
        pieces.add([...piece, if (crossing != piece.last) crossing]);
        piece = [crossing];
        cut++;
      }
      piece.add(end);
    }
    pieces.add(piece);
  } else {
    for (var j = 0; j < items.length; j++) {
      final first = j * (line.length - 1) ~/ items.length;
      final last = (j + 1) * (line.length - 1) ~/ items.length;
      pieces.add(line.sublist(first, last + 1));
    }
  }
  // Items beyond the end of the line get a piece of nothing at its end.
  while (pieces.length < items.length) {
    pieces.add([line.last]);
  }
  return [
    for (final piece in pieces)
      _Item(piece, piece.reversed.toList(), stroke: stroke),
  ];
}

/// The shapes of [from] moving into those of [to], one per pair.
ShapesMorph _morphPairs(
  Mark from,
  Mark to,
  List<(_Item, _Item)> pairs,
) {
  final starts = <Float64List>[];
  final ends = <Float64List>[];
  final startStrokes = Float64List(pairs.length);
  final endStrokes = Float64List(pairs.length);
  for (final (i, (start, end)) in pairs.indexed) {
    startStrokes[i] = start.stroke;
    endStrokes[i] = end.stroke;
    // As many points on both sides, on the top and on the bottom: the top
    // of one goes to the top of the other.
    final count = math.max(
      math.max(start.top.length, end.top.length),
      math.max(start.bottom.length, end.bottom.length),
    );
    starts.add(_ring(start.top, start.bottom, count));
    ends.add(_ring(end.top, end.bottom, count));
  }
  return (
    ShapesMark(
      key: from.key,
      shapes: starts,
      color: colorOf(from),
      strokeWidths: startStrokes,
      colors: _colorsOf([for (final (start, _) in pairs) start], from),
    ),
    ShapesMark(
      key: to.key,
      shapes: ends,
      color: colorOf(to),
      strokeWidths: endStrokes,
      colors: _colorsOf([for (final (_, end) in pairs) end], to),
    ),
  );
}

/// The color of each of [items], or null when none has its own: they all
/// have that of [mark].
List<Color>? _colorsOf(List<_Item> items, Mark mark) =>
    items.any((item) => item.color != null)
        ? [for (final item in items) item.color ?? colorOf(mark)]
        : null;

/// [top] then [bottom], each spread over [count] points (by default, as many
/// as the longest of the two).
Float64List _ring(List<Offset> top, List<Offset> bottom, [int? count]) {
  count ??= math.max(top.length, bottom.length);
  Float64List spread(List<Offset> side) => densify(
        Float64List.fromList([
          for (final point in side) ...[point.dx, point.dy],
        ]),
        count!,
      );
  return Float64List.fromList([...spread(top), ...spread(bottom)]);
}

ShapesMark _shapesOf(Mark mark, List<_Item> items) => ShapesMark(
      key: mark.key,
      shapes: [for (final item in items) _ring(item.top, item.bottom)],
      color: colorOf(mark),
      strokeWidths:
          Float64List.fromList([for (final item in items) item.stroke]),
      colors: _colorsOf(items, mark),
    );

/// [mark] under [key]: the end of a morph read backwards, or of [mark]
/// absorbed by another mark, keeps the key of the mark it stands for.
ShapesMark _reversed(ShapesMark mark, Object key) => ShapesMark(
      key: key,
      shapes: mark.shapes,
      color: mark.color,
      strokeWidths: mark.strokeWidths,
      colors: mark.colors,
    );

_Item _closest(List<_Item> items, double x) => items.reduce(
      (closest, item) =>
          (item.x - x).abs() < (closest.x - x).abs() ? item : closest,
    );
