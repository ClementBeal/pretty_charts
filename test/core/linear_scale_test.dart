import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/src/core/linear_scale.dart';

void main() {
  const scale = LinearScale(1990, 2000);

  test('maps the domain onto 0..1', () {
    expect(scale.normalize(1990), 0);
    expect(scale.normalize(1995), 0.5);
    expect(scale.normalize(2000), 1);
  });

  test('maps values outside the domain outside 0..1', () {
    expect(scale.normalize(1980), -1);
    expect(scale.normalize(2010), 2);
  });

  test('denormalize is the inverse of normalize', () {
    expect(scale.denormalize(0.5), 1995);
    expect(scale.denormalize(scale.normalize(1993.7)), closeTo(1993.7, 1e-9));
  });

  test('works with a reversed domain', () {
    const reversed = LinearScale(10, 0);
    expect(reversed.normalize(10), 0);
    expect(reversed.normalize(0), 1);
  });
}
