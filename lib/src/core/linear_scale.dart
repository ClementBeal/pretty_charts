import 'core.dart';

/// Maps [min]..[max] linearly onto 0..1.
///
/// Values outside the domain map outside 0..1 (a value below [min] gives a
/// negative position): clipping is done when drawing, not here.
final class LinearScale implements Scale {
  const LinearScale(this.min, this.max)
      : assert(min != max, 'A scale domain cannot be empty: min == max');

  final double min;
  final double max;

  @override
  double normalize(double value) => (value - min) / (max - min);

  @override
  double denormalize(double position) => min + position * (max - min);
}
