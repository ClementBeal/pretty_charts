import 'dart:math' as math;

/// [value] in scientific notation, as read on a chart: `2×10⁸`, `1.5×10⁻⁶`,
/// or `10⁹` when the number before the power is 1. `0` for 0.
///
/// The number before the power has up to [maxDecimals] decimals, without
/// trailing zeros.
String formatScientific(double value, {int maxDecimals = 2}) {
  if (value == 0 || !value.isFinite) return value == 0 ? '0' : '$value';
  var power = (math.log(value.abs()) / math.ln10).floor();
  final decimalsFactor = math.pow(10, maxDecimals);
  var mantissa =
      (value / _powerOfTen(power) * decimalsFactor).round() / decimalsFactor;
  // 9.999 rounds to 10, and log can be off by a hair: 1000 gives a power of
  // 2 and a mantissa of 10. Either way, 10×10² is 10³.
  if (mantissa.abs() >= 10) {
    mantissa /= 10;
    power++;
  }
  final powerText = '10${_superscript(power)}';
  final mantissaText = _withoutTrailingZeros(
    mantissa.toStringAsFixed(maxDecimals),
  );
  return switch (mantissaText) {
    '1' => powerText,
    '-1' => '-$powerText',
    _ => '$mantissaText×$powerText',
  };
}

/// 10 to the [power], exact for negative powers too: 1 / 1000 is 0.001,
/// whereas math.pow(10, -3) is 0.0010000000000000002.
double _powerOfTen(int power) => power >= 0
    ? math.pow(10, power).toDouble()
    : 1 / math.pow(10, -power).toDouble();

/// `2.50` gives `2.5`, `2.00` gives `2`.
String _withoutTrailingZeros(String number) =>
    number.contains('.') ? number.replaceFirst(RegExp(r'\.?0+$'), '') : number;

String _superscript(int number) => [
      for (final character in number.toString().split(''))
        _superscripts[character]!,
    ].join();

const _superscripts = {
  '-': '⁻', '0': '⁰', '1': '¹', '2': '²', '3': '³', //
  '4': '⁴', '5': '⁵', '6': '⁶', '7': '⁷', '8': '⁸', '9': '⁹',
};
