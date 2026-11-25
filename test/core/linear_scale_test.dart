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

  group('ticks', () {
    test('picks round values', () {
      expect(const LinearScale(0, 10).ticks(5), [0, 2, 4, 6, 8, 10]);
      expect(
        const LinearScale(1990, 2000).ticks(5),
        [1990, 1992, 1994, 1996, 1998, 2000],
      );
    });

    test('only returns ticks inside the domain', () {
      expect(const LinearScale(-1.5, 1.5).ticks(5),
          [-1.5, -1, -0.5, 0, 0.5, 1, 1.5]);
      expect(const LinearScale(0.3, 9.7).ticks(5), [2, 4, 6, 8]);
    });

    test('gives exact decimal values', () {
      expect(
        const LinearScale(0, 1).ticks(5),
        [0, 0.2, 0.4, 0.6, 0.8, 1],
      );
    });

    test('are ascending for a reversed domain', () {
      expect(const LinearScale(10, 0).ticks(5), [0, 2, 4, 6, 8, 10]);
    });
  });
}
