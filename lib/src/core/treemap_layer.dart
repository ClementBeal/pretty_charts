import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'core.dart';

/// Writes the label of a tile from its [name], its [value] and its [share]
/// of the total, between 0 and 1.
typedef TreemapLabelFormat = String Function(
  String name,
  double value,
  double share,
);

/// Tiles of a whole, one per value, each with an area in proportion to it,
/// laid out to be as square as they can.
///
/// The tiles fill the square from 0 to 1 along x and y, the largest at the
/// top left: in a `Cartesian` with both scales from 0 to 1, they fill the
/// plot. The layer does not know the size of the plot: [aspectRatio] tells
/// it, so that the tiles come out square.
///
/// The tiles come as lists, or as [items] of any type, which may have
/// [children]: an item with children is a group of tiles, one per child, as
/// countries in their continent.
///
/// ```dart
/// LayoutBuilder(
///   builder: (context, constraints) => Chart(
///     coord: Cartesian(x: LinearScale(0, 1), y: LinearScale(0, 1)),
///     layers: [
///       TreemapLayer.from(continents, key: 'population',
///           value: (place) => place.population, name: (place) => place.name,
///           color: (continent) => continent.color,
///           children: (place) => place.countries,
///           aspectRatio: constraints.maxWidth / constraints.maxHeight),
///     ],
///   ),
/// )
/// ```
///
/// Each item at the top has its line in a `ChartLegend`. The pointer hits a
/// tile: the [ChartHit] has its index, and its item when the tiles come from
/// items.
///
/// The name of a tile is what it is: when the data changes, each tile moves
/// to the tile of the same name in the same group, a new one growing from
/// nothing and one that leaves shrinking to nothing.
final class TreemapLayer<T> extends ChartLayer {
  const TreemapLayer({
    required super.key,
    required List<double> values,
    required List<String> names,
    required List<Color> colors,
    this.aspectRatio = 1,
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

  /// [value] is called on the items without children only: the value of a
  /// group is the sum of the values of its children. [color] is called on
  /// the items of [items] only: the tiles of a group take its color.
  const TreemapLayer.from(
    List<T> this.items, {
    required super.key,
    required num Function(T item) value,
    required String Function(T item) name,
    required Color Function(T item) color,
    List<T> Function(T item)? children,
    this.aspectRatio = 1,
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

  /// The objects the tiles come from, or null when they come as lists.
  final List<T>? items;

  final List<double>? _values;
  final List<String>? _names;
  final List<Color>? _colors;
  final num Function(T item)? _valueOf;
  final String Function(T item)? _nameOf;
  final Color Function(T item)? _colorOf;
  final List<T> Function(T item)? _childrenOf;

  /// The width of the plot over its height, which the tiles are laid out
  /// for: 2 for a plot twice as wide as it is high. In a plot of another
  /// shape, they are stretched.
  final double aspectRatio;

  /// Writes a text in the middle of each tile; none when null. A text that
  /// does not fit in its tile is left out: zooming in on small tiles shows
  /// theirs. By default, the name of the tile.
  final TreemapLabelFormat? label;

  final Color labelColor;

  /// In pixels.
  final double labelFontSize;

  /// The line between the tiles.
  final Color borderColor;

  /// In pixels. No line at 0.
  final double borderWidth;

  /// What [label] writes by default: the name of the tile.
  static String writeName(String name, double value, double share) => name;

  /// The key of the texts of the tiles: the tiles themselves have [key].
  Object get labelsKey => (key, #labels);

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
    final tiles = _layout();
    final total = _tree().fold(0.0, (sum, node) => sum + node.value);

    final corners = Float64List(tiles.length * 4);
    for (final (i, tile) in tiles.indexed) {
      corners.setAll(i * 4, tile.corners);
    }
    final colors = [for (final tile in tiles) tile.node.color];
    final keys = [for (final tile in tiles) tile.node.key];

    return [
      RectsMark(
        key: key,
        corners: corners,
        // What stands for the whole treemap: the color of its largest tile.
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
            for (final tile in tiles) ...[
              (tile.corners[0] + tile.corners[2]) / 2,
              (tile.corners[1] + tile.corners[3]) / 2,
            ],
          ]),
          texts: [
            for (final tile in tiles)
              label(tile.node.name, tile.node.value, tile.node.value / total),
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
      return [
        for (final item in items) _nodeOf(item, null, _colorOf!(item)),
      ];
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
    // Within its group: two continents may have a country of the same name.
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

  /// A value of 0, negative or missing takes no room: it has no tile.
  static double _cleaned(double value) =>
      value.isFinite ? math.max(0, value) : 0;

  /// The tiles of the items without children, in the order of the marks.
  List<_Tile> _layout() {
    final tiles = <_Tile>[];
    // Laid out in a rectangle of the shape of the plot, y going down, then
    // brought back to the square from 0 to 1, y going up.
    void place(_Node node, Rect rect) {
      if (node.children.isEmpty) {
        tiles.add((
          node: node,
          corners: [
            rect.left / aspectRatio,
            1 - rect.bottom,
            rect.right / aspectRatio,
            1 - rect.top,
          ],
        ));
      } else {
        _squarify(node.children, rect, place);
      }
    }

    _squarify(_tree(), Rect.fromLTWH(0, 0, aspectRatio, 1), place);
    return tiles;
  }
}

/// Lays [nodes] out in [rect], each with an area in proportion to its value,
/// and calls [place] with each one and its rectangle. Those without a value
/// are left out.
///
/// The squarified layout of Bruls, Huizing and van Wijk: from the largest
/// to the smallest, the nodes go in rows along the shorter side of the room
/// left, a row taking one more node as long as that makes its worst
/// rectangle closer to a square.
void _squarify(
  List<_Node> nodes,
  Rect rect,
  void Function(_Node node, Rect rect) place,
) {
  // Sorted from the largest, those of the same value in their order.
  final sorted = [
    for (final (i, node) in nodes.indexed)
      if (node.value > 0) (i, node),
  ]..sort((a, b) {
      final byValue = b.$2.value.compareTo(a.$2.value);
      return byValue != 0 ? byValue : a.$1.compareTo(b.$1);
    });
  final total = sorted.fold(0.0, (sum, entry) => sum + entry.$2.value);
  if (total <= 0 || rect.isEmpty) return;
  final areaPerValue = rect.width * rect.height / total;
  double areaOf(int index) => sorted[index].$2.value * areaPerValue;

  var room = rect;
  var start = 0;
  while (start < sorted.length) {
    final side = math.min(room.width, room.height);
    // The row from [start] to [end], excluded.
    var end = start + 1;
    var rowArea = areaOf(start);
    var worst = _worstRatio(rowArea, areaOf(start), areaOf(start), side);
    while (end < sorted.length) {
      final widerArea = rowArea + areaOf(end);
      // Sorted: the first is the largest, the new one the smallest.
      final widerWorst =
          _worstRatio(widerArea, areaOf(start), areaOf(end), side);
      if (widerWorst > worst) break;
      (rowArea, worst) = (widerArea, widerWorst);
      end++;
    }

    final isLast = end == sorted.length;
    // Across the room, a column on the left of a wide room, a row at the
    // top of a high one. The last row takes all that is left, so that
    // rounding errors leave no gap.
    if (room.width >= room.height) {
      final thickness = isLast ? room.width : rowArea / room.height;
      var top = room.top;
      for (var i = start; i < end; i++) {
        final bottom = i == end - 1 ? room.bottom : top + areaOf(i) / thickness;
        place(
          sorted[i].$2,
          Rect.fromLTRB(room.left, top, room.left + thickness, bottom),
        );
        top = bottom;
      }
      room = Rect.fromLTRB(
        room.left + thickness,
        room.top,
        room.right,
        room.bottom,
      );
    } else {
      final thickness = isLast ? room.height : rowArea / room.width;
      var left = room.left;
      for (var i = start; i < end; i++) {
        final right = i == end - 1 ? room.right : left + areaOf(i) / thickness;
        place(
          sorted[i].$2,
          Rect.fromLTRB(left, room.top, right, room.top + thickness),
        );
        left = right;
      }
      room = Rect.fromLTRB(
        room.left,
        room.top + thickness,
        room.right,
        room.bottom,
      );
    }
    start = end;
  }
}

/// How far from a square the worst rectangle of a row of [rowArea] is, laid
/// along a side of length [side]: its longer side over its shorter one. The
/// worst is the largest or the smallest one, of areas [largest] and
/// [smallest].
double _worstRatio(
  double rowArea,
  double largest,
  double smallest,
  double side,
) {
  final sideSquared = side * side;
  final rowSquared = rowArea * rowArea;
  return math.max(
    sideSquared * largest / rowSquared,
    rowSquared / (sideSquared * smallest),
  );
}

/// An item of a treemap: a tile, or a group of tiles when it has children.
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

  /// For a group, the sum of the values of its children.
  final double value;

  final Color color;

  /// The object it comes from, or null when the tiles come as lists.
  final Object? item;

  final List<_Node> children;
}

/// A tile, as two opposite corners in data coordinates like those of a
/// [RectsMark]: left, bottom, right, top.
typedef _Tile = ({_Node node, List<double> corners});
