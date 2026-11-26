import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';

/// Writes the name of a node of a Sankey diagram from its [name] and its
/// [value]: the larger of what comes in and what goes out of it.
typedef SankeyLabelFormat = String Function(String name, double value);

/// Flows from stage to stage: each node a bar, as high as what goes
/// through it, and each link a band from the node it leaves to the one it
/// reaches, as wide as its value. Where energy comes from and where it
/// goes, how visitors move through the pages of a site.
///
/// The nodes stand in columns: those no link reaches in the first one, and
/// each other node one column after the furthest node that reaches it. In
/// each column, they come in the order they first appear in the links,
/// from the top. A link going back to an earlier column, in a loop, is
/// drawn backwards.
///
/// The diagram fills the square from 0 to 1 along x and y: it is drawn in
/// a `Cartesian` with both scales from 0 to 1, with no axes:
///
/// ```dart
/// Chart(
///   coord: Cartesian(x: LinearScale(0, 1), y: LinearScale(0, 1)),
///   layers: [
///     SankeyLayer.from(flows, key: 'energy',
///         from: (flow) => flow.source, to: (flow) => flow.use,
///         value: (flow) => flow.terawattHours,
///         color: (node) => colors[node]!),
///   ],
/// )
/// ```
///
/// The name of each node is written beside it, on its right, or on its left
/// in the last column. Each node has its line in a `ChartLegend`. The
/// pointer hits a node, whose [ChartHit] has its name as item, or a link,
/// whose hit has its item when the links come from items; the links are
/// the marks of key [linksKey].
final class SankeyLayer<T> extends ChartLayer {
  const SankeyLayer({
    required super.key,
    required List<String> from,
    required List<String> to,
    required List<double> values,
    required this.color,
    this.focused,
    this.nodeWidth = 0.02,
    this.nodeGap = 0.04,
    this.linkOpacity = 0.4,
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

  const SankeyLayer.from(
    List<T> this.items, {
    required super.key,
    required String Function(T item) from,
    required String Function(T item) to,
    required num Function(T item) value,
    required this.color,
    this.focused,
    this.nodeWidth = 0.02,
    this.nodeGap = 0.04,
    this.linkOpacity = 0.4,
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

  /// The color of each node, by its name. A link has the color of the node
  /// it leaves.
  final Color Function(String node) color;

  /// The node whose links stand out, the others fading away, or null for
  /// none: the node the user picked.
  final String? focused;

  /// The width of the nodes, in data units along x.
  final double nodeWidth;

  /// Between two nodes of the same column, in data units along y.
  final double nodeGap;

  /// How opaque the links are, between 0 and 1, so that those crossing
  /// show through each other.
  final double linkOpacity;

  /// Writes a text beside each node; none when null. By default, the name
  /// of the node.
  final SankeyLabelFormat? label;

  final Color labelColor;

  /// In pixels.
  final double labelFontSize;

  /// What [label] writes by default: the name of the node.
  static String writeName(String name, double value) => name;

  /// The key of the links: the nodes themselves have [key].
  Object get linksKey => (key, #links);

  /// The key of the names of the nodes written on their right.
  Object get labelsKey => (key, #labels);

  /// The key of the names of the nodes of the last column, written on their
  /// left.
  Object get lastLabelsKey => (key, #lastLabels);

  /// How much of [linkOpacity] the links away from [focused] keep.
  static const _fadedOpacity = 0.15;

  /// The points along each edge of a link: every link has as many, so that
  /// one moves into another point by point.
  static const _curvePoints = 32;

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

  @override
  List<LegendEntry> get legendEntries => [
        for (final node in _layout().nodes.keys)
          (label: node, symbol: LegendSymbol.box, color: color(node)),
      ];

  @override
  Object? itemOfMark(Object markKey, int index) {
    if (markKey == key) return _layout().nodes.keys.elementAtOrNull(index);
    if (markKey == linksKey) return items?[_links[index]];
    return null;
  }

  /// The nodes in the order they first appear, each with its column and
  /// value, and the number of columns.
  ({Map<String, ({int column, double value})> nodes, int columns}) _layout() {
    final links = _links;
    final incoming = <String, double>{};
    final outgoing = <String, double>{};
    final names = <String>{};
    for (final i in links) {
      final (from, to) = (_fromAt(i), _toAt(i));
      names.addAll([from, to]);
      outgoing.update(from, (sum) => sum + _valueAt(i),
          ifAbsent: () => _valueAt(i));
      incoming.update(to, (sum) => sum + _valueAt(i),
          ifAbsent: () => _valueAt(i));
    }
    // Each node one column after the furthest node that reaches it. A
    // column never goes beyond the number of nodes, so that a loop ends.
    final columns = {for (final name in names) name: 0};
    for (var pass = 0; pass < names.length; pass++) {
      var moved = false;
      for (final i in links) {
        final (from, to) = (_fromAt(i), _toAt(i));
        final column = columns[from]! + 1;
        if (column > columns[to]! && column < names.length) {
          columns[to] = column;
          moved = true;
        }
      }
      if (!moved) break;
    }
    return (
      nodes: {
        for (final name in names)
          name: (
            column: columns[name]!,
            value: math.max(incoming[name] ?? 0, outgoing[name] ?? 0),
          ),
      },
      columns: columns.values.fold(0, math.max) + 1,
    );
  }

  @override
  List<Mark> build() {
    assert(
      items != null ||
          (_from!.length == _values!.length && _to!.length == _values.length),
      'from, to and values must have the same length',
    );
    final (:nodes, :columns) = _layout();
    final names = nodes.keys.toList();

    // The same height per value in every column, so that the fullest one
    // fills the height.
    final byColumn = List.generate(columns, (_) => <String>[]);
    for (final name in names) {
      byColumn[nodes[name]!.column].add(name);
    }
    var heightPerValue = double.infinity;
    for (final column in byColumn) {
      if (column.isEmpty) continue;
      final total = column.fold(0.0, (sum, name) => sum + nodes[name]!.value);
      final room = 1 - nodeGap * (column.length - 1);
      if (total > 0) heightPerValue = math.min(heightPerValue, room / total);
    }
    if (!heightPerValue.isFinite || heightPerValue < 0) heightPerValue = 0;

    // Each node as left, bottom, right, top; each column centered along y.
    final rects = <String, List<double>>{};
    for (final (c, column) in byColumn.indexed) {
      final height = column.fold(
            0.0,
            (sum, name) => sum + nodes[name]!.value * heightPerValue,
          ) +
          nodeGap * math.max(0, column.length - 1);
      final left = columns == 1 ? 0.0 : c / (columns - 1) * (1 - nodeWidth);
      var top = (1 + height) / 2;
      for (final name in column) {
        final bottom = top - nodes[name]!.value * heightPerValue;
        rects[name] = [left, bottom, left + nodeWidth, top];
        top = bottom - nodeGap;
      }
    }

    // Along each node, the links leaving it, and those reaching it, from
    // the top in the order of the nodes at their other end: they cross as
    // little as they can.
    final links = _links;
    double middleOf(String node) => (rects[node]![1] + rects[node]![3]) / 2;
    final leaving = [...links]
      ..sort((a, b) => middleOf(_toAt(b)).compareTo(middleOf(_toAt(a))));
    final reaching = [...links]
      ..sort((a, b) => middleOf(_fromAt(b)).compareTo(middleOf(_fromAt(a))));
    final sourceTops = <int, double>{};
    final targetTops = <int, double>{};
    final leavingCursors = {for (final name in names) name: rects[name]![3]};
    final reachingCursors = {for (final name in names) name: rects[name]![3]};
    for (final i in leaving) {
      sourceTops[i] = leavingCursors[_fromAt(i)]!;
      leavingCursors[_fromAt(i)] =
          sourceTops[i]! - _valueAt(i) * heightPerValue;
    }
    for (final i in reaching) {
      targetTops[i] = reachingCursors[_toAt(i)]!;
      reachingCursors[_toAt(i)] = targetTops[i]! - _valueAt(i) * heightPerValue;
    }

    final bands = <Float64List>[];
    final bandColors = <Color>[];
    for (final i in links) {
      final (from, to) = (_fromAt(i), _toAt(i));
      final thickness = _valueAt(i) * heightPerValue;
      bands.add(
        _band(
          rects[from]![2],
          sourceTops[i]!,
          rects[to]![0],
          targetTops[i]!,
          thickness,
        ),
      );
      final faded = focused != null && from != focused && to != focused;
      bandColors.add(
        color(from).withValues(
          alpha: linkOpacity * (faded ? _fadedOpacity : 1),
        ),
      );
    }

    final corners = Float64List(names.length * 4);
    for (final (i, name) in names.indexed) {
      corners.setAll(i * 4, rects[name]!);
    }
    final colors = [for (final name in names) color(name)];
    final last = [
      for (final name in names)
        if (columns > 1 && nodes[name]!.column == columns - 1) name,
    ];
    final others = [
      for (final name in names)
        if (!last.contains(name)) name,
    ];
    TextMark labels(Object key, List<String> names, TextAnchor anchor) =>
        TextMark(
          key: key,
          positions: Float64List.fromList([
            for (final name in names) ...[
              anchor == TextAnchor.start ? rects[name]![2] : rects[name]![0],
              middleOf(name),
            ],
          ]),
          texts: [for (final name in names) label!(name, nodes[name]!.value)],
          color: labelColor,
          fontSize: labelFontSize,
          itemKeys: names,
          anchor: anchor,
        );

    return [
      ShapesMark(
        key: linksKey,
        shapes: bands,
        color: bandColors.firstOrNull ?? const Color(0x00000000),
        colors: bandColors,
        strokeWidths: Float64List(bands.length),
      ),
      RectsMark(
        key: key,
        corners: corners,
        // What stands for the whole diagram: the color of its first node.
        color: colors.firstOrNull ?? const Color(0x00000000),
        colors: colors,
        itemKeys: names,
      ),
      if (label != null) ...[
        labels(labelsKey, others, TextAnchor.start),
        labels(lastLabelsKey, last, TextAnchor.end),
      ],
    ];
  }

  /// The outline of a link [thickness] high, from the right side of a node
  /// at x [fromX], where its top is at [fromTop], to the left side of
  /// another at [toX], where its top is at [toTop]: along its top edge, an S
  /// curve, then back along its bottom edge.
  static Float64List _band(
    double fromX,
    double fromTop,
    double toX,
    double toTop,
    double thickness,
  ) {
    final points = Float64List((_curvePoints + 1) * 4);
    for (var j = 0; j <= _curvePoints; j++) {
      final t = j / _curvePoints;
      // Easing in and out along y as it goes along x: it leaves and reaches
      // the nodes horizontally.
      final x = fromX + (toX - fromX) * t;
      final ease = t * t * (3 - 2 * t);
      final top = fromTop + (toTop - fromTop) * ease;
      points
        ..[j * 2] = x
        ..[j * 2 + 1] = top;
      final back = (_curvePoints + 1) * 2 + (_curvePoints - j) * 2;
      points
        ..[back] = x
        ..[back + 1] = top - thickness;
    }
    return points;
  }
}
