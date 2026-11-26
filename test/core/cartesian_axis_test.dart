import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/src/core/cartesian.dart';
import 'package:pretty_charts/src/core/cartesian_axis.dart';
import 'package:pretty_charts/src/core/linear_scale.dart';

void main() {
  const coord = Cartesian(x: LinearScale(0, 10), y: LinearScale(0, 10));

  test('the bottom axis needs room below the plot, not above', () {
    final margins = const CartesianAxis.bottom().measure(coord);

    expect(margins.bottom, greaterThan(0));
    expect(margins.top, 0);
  });

  test('the left axis needs room left of the plot, not right', () {
    final margins = const CartesianAxis.left().measure(coord);

    expect(margins.left, greaterThan(0));
    expect(margins.right, 0);
  });

  test('a title takes more room, across the axis', () {
    const withoutTitle = CartesianAxis.left();
    const withTitle = CartesianAxis.left(title: 'Speed (m/s)');

    expect(
      withTitle.measure(coord).left,
      greaterThan(withoutTitle.measure(coord).left),
    );
  });
}
