import 'dart:typed_data';

/// Packs two coordinate lists into the `x0, y0, x1, y1, …` layout of marks.
Float64List interleave(List<double> xValues, List<double> yValues) {
  assert(
    xValues.length == yValues.length,
    'x has ${xValues.length} values but y has ${yValues.length}',
  );

  final interleaved = Float64List(xValues.length * 2);
  for (var i = 0; i < xValues.length; i++) {
    interleaved[i * 2] = xValues[i];
    interleaved[i * 2 + 1] = yValues[i];
  }
  return interleaved;
}
