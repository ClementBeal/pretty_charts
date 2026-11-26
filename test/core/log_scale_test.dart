import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

void main() {
  test('gives the same room to each power of ten', () {
    const scale = LogScale(1, 1000);

    expect(scale.normalize(1), 0);
    expect(scale.normalize(10), closeTo(1 / 3, 1e-12));
    expect(scale.normalize(100), closeTo(2 / 3, 1e-12));
    expect(scale.denormalize(0.5), closeTo(31.62, 0.01));
  });

  test('cannot place 0 or below', () {
    expect(const LogScale(1, 10).normalize(0).isFinite, isFalse);
  });

  group('ticks', () {
    test('every power of ten, or every few over many of them', () {
      expect(const LogScale(1, 1e6).ticks(5), [1, 100, 1e4, 1e6]);
      expect(const LogScale(0.001, 1).ticks(5), [0.001, 0.01, 0.1, 1]);
    });

    test('1, 2 and 5 times each power of ten over a few of them', () {
      expect(
        const LogScale(1, 1000).ticks(10),
        [1, 2, 5, 10, 20, 50, 100, 200, 500, 1000],
      );
    });

    test('round values below one power of ten, like a linear scale', () {
      expect(
        const LogScale(20, 80).ticks(5),
        [20, 30, 40, 50, 60, 70, 80],
      );
    });

    test('plain numbers near 1, powers of ten beyond', () {
      expect(
        const LogScale(1e-6, 1e6).tickLabels([1e-6, 2e-5, 0.001, 1, 1000, 1e6]),
        ['10⁻⁶', '2×10⁻⁵', '0.001', '1', '1000', '10⁶'],
      );
    });
  });

  test('interpolates in powers of ten', () {
    final halfway = const LogScale(1, 10).lerpTo(const LogScale(1, 1000), 0.5)!;

    expect(halfway.min, closeTo(1, 1e-9));
    expect(halfway.max, closeTo(100, 1e-9));
    expect(const LogScale(1, 10).lerpTo(const LinearScale(1, 10), 0.5), isNull);
  });

  test('zoomed keeps the focal value in place', () {
    final zoomed = const LogScale(1, 100).zoomed(0.5, 2);

    expect(zoomed.normalize(10), closeTo(0.5, 1e-12));
    expect(zoomed.max / zoomed.min, closeTo(10, 1e-9));
  });

  test('panned moves the content by a fraction of the powers of ten', () {
    final panned = const LogScale(1, 100).panned(0.5);

    expect(panned.min, closeTo(0.1, 1e-12));
    expect(panned.max, closeTo(10, 1e-12));
  });

  group('LogScale.auto', () {
    test('rounds the data to powers of ten', () {
      expect(
        LogScale.auto().fitToData((min: 3, max: 870)),
        const LogScale(1, 1000),
      );
    });

    test(
        'starts 3 powers of ten below the largest value when the data has '
        '0 or below', () {
      expect(
        LogScale.auto().fitToData((min: 0, max: 50)),
        const LogScale(0.01, 100),
      );
    });
  });
}
