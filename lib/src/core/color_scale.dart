import 'dart:ui';

/// Colors for the values of a range: from the first of [colors], at
/// position 0, to the last, at position 1, through the others evenly spread
/// between them.
///
/// ```dart
/// ColorScale.viridis.at(0.5) // the green in the middle of viridis
/// ```
final class ColorScale {
  const ColorScale(this.colors);

  final List<Color> colors;

  /// The color at [position], between 0 and 1: a position out of that range
  /// takes the color at its end.
  Color at(double position) {
    if (position.isNaN || colors.length == 1) return colors.first;
    final scaled = position.clamp(0.0, 1.0) * (colors.length - 1);
    final index = scaled.floor().clamp(0, colors.length - 2);
    return Color.lerp(colors[index], colors[index + 1], scaled - index)!;
  }

  /// From dark blue to yellow, through green: lighter as values grow, and
  /// readable by the colorblind. The default of matplotlib.
  static const viridis = ColorScale([
    Color(0xFF440154),
    Color(0xFF472D7B),
    Color(0xFF3B528B),
    Color(0xFF2C728E),
    Color(0xFF21918C),
    Color(0xFF28AE80),
    Color(0xFF5EC962),
    Color(0xFFADDC30),
    Color(0xFFFDE725),
  ]);

  /// From black to pale yellow, through purple and orange.
  static const magma = ColorScale([
    Color(0xFF000004),
    Color(0xFF1C1044),
    Color(0xFF4F127B),
    Color(0xFF812581),
    Color(0xFFB5367A),
    Color(0xFFE55064),
    Color(0xFFFB8761),
    Color(0xFFFEC287),
    Color(0xFFFCFDBF),
  ]);

  /// From light to dark green, as the days of a GitHub profile.
  static const greens = ColorScale([
    Color(0xFF9BE9A8),
    Color(0xFF40C463),
    Color(0xFF30A14E),
    Color(0xFF216E39),
  ]);

  /// From blue to red through white, for values on both sides of a middle:
  /// below and above 0, colder and warmer.
  static const blueRed = ColorScale([
    Color(0xFF2166AC),
    Color(0xFF4393C3),
    Color(0xFF92C5DE),
    Color(0xFFD1E5F0),
    Color(0xFFF7F7F7),
    Color(0xFFFDDBC7),
    Color(0xFFF4A582),
    Color(0xFFD6604D),
    Color(0xFFB2182B),
  ]);
}
