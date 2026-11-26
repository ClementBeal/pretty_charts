import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';

/// Writes the label of a segment of a sunburst from its [name], its [value]
/// and its [share] of the total, between 0 and 1.
typedef SunburstLabelFormat = String Function(
  String name,
  double value,
  double share,
);

/// A hierarchy as rings: the items at the top make the inner ring, each as
/// wide as its share of the total, and the children of each item make the
/// next ring, within the angle of their parent, as countries around their
/// continent.
///
/// The segments go along x from 0 to 1, and along y from [hole] to 1, a
/// ring per level of the hierarchy. In a `Polar` with both scales from 0 to
/// 1, they make a sunburst; in a `Cartesian`, an icicle chart, the top of
/// the hierarchy at the bottom, which rolls up into the sunburst when the
/// chart morphs.
///
/// ```dart
/// Chart(
///   coord: Polar(angle: LinearScale(0, 1), radius: LinearScale(0, 1)),
///   layers: [
///     SunburstLayer.from(continents, key: 'population',
///         value: (place) => place.population, name: (place) => place.name,
///         color: (continent) => continent.color,
///         children: (place) => place.countries),
///   ],
/// )
/// ```
///
/// The items of [items] are colored by [color]; their children take the
/// color of their parent, lighter at each level. Each item at the top has
/// its line in a `ChartLegend`. The pointer hits a segment, at any level:
/// the [ChartHit] has its item when the segments come from items.
///
/// The name of a segment is what it is: when the data changes, each one
/// moves to the segment of the same name under the same parent, a new one
/// growing between its neighbors and one that leaves shrinking there.
final class SunburstLayer<T> extends ChartLayer {
  const SunburstLayer({
    required super.key,
    required List<double> values,
    required List<String> names,
    required List<Color> colors,
    this.hole = 0.2,
    this.label = writeName,
    this.labelColor = const Color(0xFF212121),
    this.labelFontSize = 12,
    this.borderColor = const Color(0xFFFFFFFF),
    this.borderWidth = 1,
  })  : items = null,
        _values = values,
        _names = names,
        _colors = colors,
        _valueOf = null,
        _nameOf = null,
        _colorOf = null,
        _childrenOf = null;

  /// [value] is called on the items without children only: the value of an
  /// item with children is the sum of theirs. [color] is called on the items
  /// of [items] only.
  const SunburstLayer.from(
    List<T> this.items, {
    required super.key,
    required num Function(T item) value,
    required String Function(T item) name,
    required Color Function(T item) color,
    List<T> Function(T item)? children,
    this.hole = 0.2,
    this.label = writeName,
    this.labelColor = const Color(0xFF212121),
    this.labelFontSize = 12,
    this.borderColor = const Color(0xFFFFFFFF),
    this.borderWidth = 1,
  })  : _valueOf = value,
        _nameOf = name,
        _colorOf = color,
        _childrenOf = children,
        _values = null,
        _names = null,
        _colors = null;

  /// The objects at the top of the hierarchy, or null when the segments
  /// come as lists.
  final List<T>? items;

  final List<double>? _values;
  final List<String>? _names;
  final List<Color>? _colors;
  final num Function(T item)? _valueOf;
  final String Function(T item)? _nameOf;
  final Color Function(T item)? _colorOf;
  final List<T> Function(T item)? _childrenOf;

  /// Where the inner ring starts along y, between 0 and 1: in a `Polar`,
  /// the part of the radius left empty in the middle.
  final double hole;

  /// Writes a text in the middle of each segment; none when null. A text
  /// that does not fit in its segment is left out. By default, the name of
  /// the segment.
  final SunburstLabelFormat? label;

  final Color labelColor;

  /// In pixels.
  final double labelFontSize;

  /// The line between the segments.
  final Color borderColor;

  /// In pixels. No line at 0.
  final double borderWidth;

  /// What [label] writes by default: the name of the segment.
  static String writeName(String name, double value, double share) => name;

  /// The key of the texts of the segments: the segments themselves have
  /// [key].
  Object get labelsKey => (key, #labels);

  /// How much lighter a ring is than the one inside it.
  static const _lighterPerLevel = 0.2;

  @override
  List<LegendEntry> get legendEntries => [
        for (final node in _tree())
          (label: node.name, symbol: LegendSymbol.box, color: node.color),
      ];

  @override
  T? itemAt(int index) => _layout()[index].node.item as T?;

  @override
  List<Mark> build() {
    assert(
      items != null ||
          (_names!.length == _values!.length &&
              _colors!.length == _values.length),
      'values, names and colors must have the same length',
    );
    final segments = _layout();
    final total = _tree().fold(0.0, (sum, node) => sum + node.value);

    final corners = Float64List(segments.length * 4);
    for (final (i, segment) in segments.indexed) {
      corners.setAll(i * 4, segment.corners);
    }
    final colors = [for (final segment in segments) segment.color];
    final keys = [for (final segment in segments) segment.node.key];

    return [
      RectsMark(
        key: key,
        corners: corners,
        // What stands for the whole sunburst: the color of its first segment.
        color: colors.firstOrNull ?? const Color(0x00000000),
        colors: colors,
        itemKeys: keys,
        borderColor: borderColor,
        borderWidth: borderWidth,
      ),
      if (label case final label?)
        TextMark(
          key: labelsKey,
          positions: Float64List.fromList([
            for (final segment in segments) ...[
              (segment.corners[0] + segment.corners[2]) / 2,
              (segment.corners[1] + segment.corners[3]) / 2,
            ],
          ]),
          texts: [
            for (final segment in segments)
              label(
                segment.node.name,
                segment.node.value,
                total > 0 ? segment.node.value / total : 0,
              ),
          ],
          color: labelColor,
          fontSize: labelFontSize,
          itemKeys: keys,
          bounds: corners,
        ),
    ];
  }

  /// The items at the top, with their children.
  List<_Node> _tree() {
    if (items case final items?) {
      return [for (final item in items) _nodeOf(item, null, _colorOf!(item))];
    }
    return [
      for (var i = 0; i < _values!.length; i++)
        _Node(
          name: _names![i],
          key: _names[i],
          value: _cleaned(_values[i]),
          color: _colors![i],
        ),
    ];
  }

  _Node _nodeOf(T item, Object? parentKey, Color color) {
    final name = _nameOf!(item);
    // Under its parent: two continents may have a country of the same name.
    final key = parentKey == null ? name : (parentKey, name);
    final children = [
      for (final child in _childrenOf?.call(item) ?? <T>[])
        _nodeOf(child, key, color),
    ];
    return _Node(
      name: name,
      key: key,
      value: children.isEmpty
          ? _cleaned(_valueOf!(item).toDouble())
          : children.fold(0.0, (sum, child) => sum + child.value),
      color: color,
      item: item,
      children: children,
    );
  }

  /// A value of 0, negative or missing takes no room: it has no segment.
  static double _cleaned(double value) =>
      value.isFinite ? math.max(0, value) : 0;

  /// The segments of every item, parents before their children.
  List<_Segment> _layout() {
    final tree = _tree();
    int depthOf(_Node node) => 1 + node.children.map(depthOf).fold(0, math.max);
    final depth = tree.map(depthOf).fold(0, math.max);
    if (depth == 0) return const [];
    final ringWidth = (1 - hole) / depth;
    final total = tree.fold(0.0, (sum, node) => sum + node.value);
    if (total <= 0) return const [];

    final segments = <_Segment>[];
    void place(
        List<_Node> nodes, double start, double turnPerValue, int level) {
      var from = start;
      for (final node in nodes) {
        final to = from + node.value * turnPerValue;
        if (node.value > 0) {
          final inner = hole + level * ringWidth;
          segments.add((
            node: node,
            corners: [from, inner, to, inner + ringWidth],
            color: Color.lerp(
              node.color,
              const Color(0xFFFFFFFF),
              1 - math.pow(1 - _lighterPerLevel, level).toDouble(),
            )!,
          ));
          place(node.children, from, turnPerValue, level + 1);
        }
        from = to;
      }
    }

    place(tree, 0, 1 / total, 0);
    return segments;
  }
}

/// An item of a sunburst, with its children.
final class _Node {
  const _Node({
    required this.name,
    required this.key,
    required this.value,
    required this.color,
    this.item,
    this.children = const [],
  });

  final String name;

  /// The name, within the keys of its parents.
  final Object key;

  /// For an item with children, the sum of their values.
  final double value;

  /// The color of the item at the top it comes from.
  final Color color;

  /// The object it comes from, or null when the segments come as lists.
  final Object? item;

  final List<_Node> children;
}

/// A segment, as two opposite corners in data coordinates like those of a
/// [RectsMark]: start, inner edge, end, outer edge; and its color.
typedef _Segment = ({_Node node, List<double> corners, Color color});
