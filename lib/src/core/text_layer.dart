import 'dart:ui';

import 'core.dart';
import 'xy_layer.dart';

/// A text centered at each (x, y): the names of regions, the values of
/// points.
///
/// The texts come as three lists, or as [items] of any type: see [XYLayer].
/// Where texts would cover one another, the later ones are left out, unless
/// [keepAll].
///
/// ```dart
/// TextLayer.from(soilClasses, key: 'names', x: (c) => c.middle.silt,
///     y: (c) => c.middle.clay, text: (c) => c.name, color: ...)
/// TextLayer(key: 'values', x: months, y: rainfall,
///     text: [for (final mm in rainfall) '$mm'], offset: Offset(0, -10), ...)
/// ```
///
/// Texts do not change the automatic scales, and the pointer does not hit
/// them.
final class TextLayer<T> extends XYLayer<T> {
  const TextLayer({
    required super.key,
    required super.x,
    required super.y,
    required List<String> text,
    required this.color,
    this.fontSize = 12,
    this.offset = Offset.zero,
    this.keepAll = false,
    this.anchor = TextAnchor.center,
  })  : _texts = text,
        _textOf = null;

  const TextLayer.from(
    super.items, {
    required super.key,
    required super.x,
    required super.y,
    required String Function(T item) text,
    required this.color,
    this.fontSize = 12,
    this.offset = Offset.zero,
    this.keepAll = false,
    this.anchor = TextAnchor.center,
  })  : _textOf = text,
        _texts = null,
        super.from();

  final List<String>? _texts;
  final String Function(T item)? _textOf;

  final Color color;

  /// In pixels.
  final double fontSize;

  /// Moves every text by this many pixels from its position: `Offset(0,
  /// -12)` writes it above its point.
  final Offset offset;

  /// Paints every text, even where it covers another one.
  final bool keepAll;

  /// Where each text stands along x from its position: centered on it, or
  /// just after it, or just before it.
  final TextAnchor anchor;

  String textAt(int index) => switch (items) {
        final items? => _textOf!(items[index]),
        null => _texts![index],
      };

  @override
  List<Mark> build() {
    assert(
      items != null || _texts!.length == length,
      'text must have as many values as x and y',
    );
    return [
      TextMark(
        key: key,
        positions: interleavedValues(),
        texts: [for (var i = 0; i < length; i++) textAt(i)],
        color: color,
        fontSize: fontSize,
        offset: offset,
        keepAll: keepAll,
        anchor: anchor,
      ),
    ];
  }
}
