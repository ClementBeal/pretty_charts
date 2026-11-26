import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

void main() {
  List<String> labelsOf(TimeScale scale, int count) =>
      scale.tickLabels(scale.ticks(count));

  test('maps dates linearly', () {
    final scale = TimeScale(DateTime(2024, 3, 1), DateTime(2024, 3, 3));

    expect(scale.normalize(TimeScale.valueOf(DateTime(2024, 3, 2))), 0.5);
    expect(TimeScale.dateOf(scale.denormalize(0.5)), DateTime(2024, 3, 2));
  });

  test('puts ticks on round hours over a day', () {
    final scale = TimeScale(DateTime(2024, 3, 1), DateTime(2024, 3, 2));

    expect(
      scale.ticks(5).map(TimeScale.dateOf),
      [
        DateTime(2024, 3, 1),
        DateTime(2024, 3, 1, 6),
        DateTime(2024, 3, 1, 12),
        DateTime(2024, 3, 1, 18),
        DateTime(2024, 3, 2),
      ],
    );
    // Each date with the largest unit it starts.
    expect(labelsOf(scale, 5), ['Mar', '06:00', '12:00', '18:00', '2 Mar']);
  });

  test('puts ticks on the start of quarters over a year', () {
    final scale = TimeScale(DateTime(2023, 11, 15), DateTime(2025, 2, 1));

    expect(labelsOf(scale, 5), ['2024', 'Apr', 'Jul', 'Oct', '2025']);
  });

  test('puts ticks on minutes, seconds and years', () {
    expect(
      labelsOf(
        TimeScale(DateTime(2024, 3, 1, 14), DateTime(2024, 3, 1, 14, 1)),
        4,
      ),
      ['14:00', '14:00:15', '14:00:30', '14:00:45', '14:01'],
    );
    expect(
      labelsOf(TimeScale(DateTime(1990), DateTime(2030)), 5),
      ['1990', '2000', '2010', '2020', '2030'],
    );
  });

  test('TimeScale.auto spans the data exactly', () {
    final first = TimeScale.valueOf(DateTime(2024, 3, 1));
    final last = TimeScale.valueOf(DateTime(2024, 5, 1));

    final fitted = TimeScale.auto().fitToData((min: first, max: last));

    expect(fitted, TimeScale(DateTime(2024, 3, 1), DateTime(2024, 5, 1)));
  });
}
