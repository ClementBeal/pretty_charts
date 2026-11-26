import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';

/// Writes the name of a node of a wheel from its [name] and its [value]: the
/// sum of the values of its links.
typedef WheelLabelFormat = String Function(String name, double value);

/// Flows between nodes: each node an arc around a circle, as long as the sum
/// of the values of its links, and each link a ribbon between the arcs of
/// its two nodes, as wide at each end as its value.
///
/// The arcs go along x from 0 to 1, and along y from 1 minus [ringWidth] to
/// 1; the ribbons go through the middle of the circle. It is drawn in a
/// `Polar` with both scales from 0 to 1, a little more along the radius to
/// leave room for the names of the nodes, written outside the circle:
///
/// ```dart
/// Chart(
///   coord: Polar(angle: LinearScale(0, 1), radius: LinearScale(0, 1.25)),
///   layers: [
///     DependencyWheelLayer.from(trades, key: 'trade',
///         from: (trade) => trade.exporter, to: (trade) => trade.importer,
///         value: (trade) => trade.amount, color: (country) => colors[country]!),
///   ],
/// )
/// ```
///
/// The nodes come in the order they first appear in the links. Each one has
/// its line in a `ChartLegend`. The pointer hits an arc, whose [ChartHit]
/// has the name of its node as item, or a ribbon, whose hit has its link
/// when the links come from items; the ribbons are the marks of key
/// [linksKey].
final class DependencyWheelLayer<T> extends ChartLayer {
  const DependencyWheelLayer({
    required super.key,
    required List<String> from,
    required List<String> to,
    required List<double> values,
    required this.color,
    this.focused,
    this.ringWidth = 0.06,
    this.gap = 0.01,
    this.linkOpacity = 0.5,
    this.label = writeName,
    this.labelColor = const Color(0xFF212121),
    this.labelFontSize = 12,
  })  : items = null,
        _from = from,
        _to = to,
        _values = values,
        _fromOf = null,
        _toOf = null,
        _valueOf = null;

  const DependencyWheelLayer.from(
    List<T> this.items, {
    required super.key,
    required String Function(T item) from,
    required String Function(T item) to,
    required num Function(T item) value,
    required this.color,
    this.focused,
    this.ringWidth = 0.06,
    this.gap = 0.01,
    this.linkOpacity = 0.5,
    this.label = writeName,
    this.labelColor = const Color(0xFF212121),
    this.labelFontSize = 12,
  })  : _fromOf = from,
        _toOf = to,
        _valueOf = value,
        _from = null,
        _to = null,
        _values = null;

  /// The links, or null when they come as lists.
  final List<T>? items;

  final List<String>? _from;
  final List<String>? _to;
  final List<double>? _values;
  final String Function(T item)? _fromOf;
  final String Function(T item)? _toOf;
  final num Function(T item)? _valueOf;

  /// The color of each node, by its name. A ribbon has the color of the node
  /// it comes from.
  final Color Function(String node) color;

  /// The node whose links stand out, the others fading away, or null for
  /// none: the node the user picked.
  final String? focused;

  /// The thickness of the arcs, as a share of the radius.
  final double ringWidth;

  /// Between two arcs, as a share of the turn.
  final double gap;

  /// How opaque the ribbons are, between 0 and 1, so that those crossing
  /// show through each other.
  final double linkOpacity;

  /// Writes a text outside each arc; none when null. By default, the name of
  /// the node.
  final WheelLabelFormat? label;

  final Color labelColor;

  /// In pixels.
  final double labelFontSize;

  /// What [label] writes by default: the name of the node.
  static String writeName(String name, double value) => name;

  /// The key of the ribbons: the arcs themselves have [key].
  Object get linksKey => (key, #links);

  /// The key of the names of the nodes.
  Object get labelsKey => (key, #labels);

  int get _length => items?.length ?? _values!.length;

  String _fromAt(int index) => switch (items) {
        final items? => _fromOf!(items[index]),
        null => _from![index],
      };

  String _toAt(int index) => switch (items) {
        final items? => _toOf!(items[index]),
        null => _to![index],
      };

  /// A value of 0, negative or missing takes no room: the link is left out.
  double _valueAt(int index) {
    final value = switch (items) {
      final items? => _valueOf!(items[index]).toDouble(),
      null => _values![index],
    };
    return value.isFinite ? math.max(0, value) : 0;
  }

  /// The indices of the links that take room.
  List<int> get _links => [
        for (var i = 0; i < _length; i++)
          if (_valueAt(i) > 0) i,
      ];

  /// The nodes in the order they first appear, with the sum of the values of
  /// their links.
  Map<String, double> get _nodes {
    final nodes = <String, double>{};
    for (final i in _links) {
      for (final node in [_fromAt(i), _toAt(i)]) {
        nodes.update(
          node,
          (sum) => sum + _valueAt(i),
          ifAbsent: () => _valueAt(i),
        );
      }
    }
    return nodes;
  }

  @override
  List<LegendEntry> get legendEntries => [
        for (final node in _nodes.keys)
          (label: node, symbol: LegendSymbol.box, color: color(node)),
      ];

  @override
  Object? itemOfMark(Object markKey, int index) {
    if (markKey == key) return _nodes.keys.elementAtOrNull(index);
    if (markKey == linksKey) return items?[_links[index]];
    return null;
  }

  @override
  List<Mark> build() {
    assert(
      items != null ||
          (_from!.length == _values!.length && _to!.length == _values.length),
      'from, to and values must have the same length',
    );
    final nodes = _nodes;
    final names = nodes.keys.toList();
    final total = nodes.values.fold(0.0, (sum, value) => sum + value);
    // A single node takes the whole turn.
    final gap = names.length > 1 ? math.min(this.gap, 0.5 / names.length) : 0;
    final turnPerValue = total > 0 ? (1 - gap * names.length) / total : 0.0;
    final inner = 1 - ringWidth;

    // Each arc, and where the next link starts along it.
    final arcs = Float64List(names.length * 4);
    final cursors = <String, double>{};
    var start = gap / 2;
    for (final (i, name) in names.indexed) {
      final end = start + nodes[name]! * turnPerValue;
      arcs.setAll(i * 4, [start, inner, end, 1]);
      cursors[name] = start;
      start = end + gap;
    }

    final links = _links;
    final ribbons = <Float64List>[];
    final ribbonColors = <Color>[];
    for (final i in links) {
      final (from, to) = (_fromAt(i), _toAt(i));
      final width = _valueAt(i) * turnPerValue;
      final sourceStart = cursors[from]!;
      cursors[from] = sourceStart + width;
      final targetStart = cursors[to]!;
      cursors[to] = targetStart + width;
      ribbons.add(
        _ribbon(
          sourceStart,
          sourceStart + width,
          targetStart,
          targetStart + width,
          inner,
        ),
      );
      final faded = focused != null && from != focused && to != focused;
      ribbonColors.add(
        color(from).withValues(
          alpha: linkOpacity * (faded ? _fadedOpacity : 1),
        ),
      );
    }

    final colors = [for (final name in names) color(name)];
    return [
      ShapesMark(
        key: linksKey,
        shapes: ribbons,
        color: ribbonColors.firstOrNull ?? const Color(0x00000000),
        colors: ribbonColors,
        strokeWidths: Float64List(ribbons.length),
      ),
      RectsMark(
        key: key,
        corners: arcs,
        // What stands for the whole wheel: the color of its first node.
        color: colors.firstOrNull ?? const Color(0x00000000),
        colors: colors,
        itemKeys: names,
      ),
      if (label case final label?)
        TextMark(
          key: labelsKey,
          positions: Float64List.fromList([
            for (var i = 0; i < names.length; i++) ...[
              (arcs[i * 4] + arcs[i * 4 + 2]) / 2,
              1,
            ],
          ]),
          texts: [for (final name in names) label(name, nodes[name]!)],
          color: labelColor,
          fontSize: labelFontSize,
          itemKeys: names,
          outward: true,
        ),
    ];
  }

  /// How much of [linkOpacity] the links away from [focused] keep.
  static const _fadedOpacity = 0.15;
}

/// Points along each curve of a ribbon: enough for it to look smooth.
const _curvePoints = 96;

/// The outline of a ribbon, as angles and radii interleaved, from the arc
/// between the angles [sourceStart] and [sourceEnd] to the one between
/// [targetStart] and [targetEnd], both at [radius].
///
/// Like a chord diagram, it goes along the first arc, then curves through
/// the middle of the circle to the second one, along it, and curves back.
/// The curves are quadratic Bézier curves with their control point in the
/// middle, computed in the plane and brought back to angles and radii: the
/// polar coord draws them back where they were.
///
/// Its points always have the same number: a ribbon moves into another one
/// point by point.
Float64List _ribbon(
  double sourceStart,
  double sourceEnd,
  double targetStart,
  double targetEnd,
  double radius,
) {
  final points = <double>[sourceStart, radius, sourceEnd, radius];

  // Adds the curve from the last point to the angle [target], then the arc
  // to [targetEnd] when given. Returns the index in [points] of its point
  // closest to the middle.
  int curveTo(double target, double? targetEnd) {
    final startAngle = points[points.length - 2];
    final start = _inPlane(startAngle, radius);
    final end = _inPlane(target, radius);
    // The curve stays between its ends, in the smaller angle between them:
    // each point is less than half a turn away from the start.
    var closest = -1;
    var closestRadius = double.infinity;
    for (final t in _curveSteps(start, end)) {
      final point = _bezier(start, end, t);
      final distance = point.distance;
      final angle = startAngle + _shortest(_angleOf(point) - startAngle);
      if (distance < closestRadius) {
        (closest, closestRadius) = (points.length, distance);
      }
      points.addAll([angle, distance]);
    }
    final targetAngle = startAngle + _shortest(target - startAngle);
    if (targetEnd != null) {
      points.addAll([
        targetAngle,
        radius,
        targetAngle + (targetEnd - target),
        radius,
      ]);
    }
    return closest;
  }

  curveTo(targetStart, targetEnd);
  final middle = curveTo(sourceStart, null);

  // Back where it started: the closing segment joins the last point to the
  // first one. A ribbon around the middle of the circle has made a turn on
  // its way: its points from the middle on are brought back by that turn,
  // through the middle itself, where angles take no room. From its point
  // closest to the middle, straight to the middle and back to that same
  // point: a slit that takes no room either, where going back to the next
  // point would cut a wedge out of the ribbon.
  final lastAngle = points[points.length - 2] +
      _shortest(sourceStart - points[points.length - 2]);
  final turns = (lastAngle - sourceStart).roundToDouble();
  final (middleAngle, middleRadius) = (points[middle], points[middle + 1]);
  final through = turns == 0
      ? [
          for (var i = 0; i < 3; i++) ...[middleAngle, middleRadius]
        ]
      : [
          middleAngle,
          0.0,
          middleAngle - turns,
          0.0,
          middleAngle - turns,
          middleRadius,
        ];
  for (var i = middle + 2; i < points.length; i += 2) {
    points[i] -= turns;
  }
  points.insertAll(middle + 2, through);
  return Float64List.fromList(points);
}

/// Where to put the points of a curve from [start] to [end], between 0 and
/// 1 excluded: at even distances along it.
///
/// The polar coord draws a segment between two points as a piece of
/// spiral, which bulges from the straight line it stands for: by about the
/// square of its length over 8 times its distance to the middle of the
/// circle. Short and even pieces keep every bulge under a pixel, where
/// even steps of the parameter would bunch the points up near the ends and
/// leave long pieces near the middle, scalloped.
List<double> _curveSteps(Offset start, Offset end) {
  const fine = 512;
  // The length of the curve from its start to each of [fine] even steps.
  final lengths = Float64List(fine + 1);
  var previous = start;
  for (var k = 1; k <= fine; k++) {
    final point = _bezier(start, end, k / fine);
    lengths[k] = lengths[k - 1] + (point - previous).distance;
    previous = point;
  }
  final total = lengths[fine];
  final steps = <double>[];
  var k = 1;
  for (var j = 1; j <= _curvePoints; j++) {
    if (total == 0) {
      steps.add(j / (_curvePoints + 1));
      continue;
    }
    final target = total * j / (_curvePoints + 1);
    while (lengths[k] < target) {
      k++;
    }
    // Between the steps k - 1 and k, in proportion.
    final within = (target - lengths[k - 1]) / (lengths[k] - lengths[k - 1]);
    steps.add((k - 1 + within) / fine);
  }
  return steps;
}

/// The point at [t] of the quadratic Bézier curve from [start] to [end]
/// with its control point in the middle of the circle.
Offset _bezier(Offset start, Offset end, double t) =>
    start * ((1 - t) * (1 - t)) + end * (t * t);

/// The point of the plane at [angle], as a share of the turn, and [radius].
Offset _inPlane(double angle, double radius) =>
    Offset.fromDirection(angle * 2 * math.pi, radius);

/// The angle of [point], as a share of the turn.
double _angleOf(Offset point) => point.direction / (2 * math.pi);

/// [turns] brought within half a turn of 0.
double _shortest(double turns) => turns - turns.roundToDouble();
