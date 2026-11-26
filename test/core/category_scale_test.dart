import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

void main() {
  final scale = CategoryScale(['Brown', 'Yale', 'MIT', 'Harvard']);

  test('puts each category in the middle of a band of its own', () {
    expect(scale.valueOf('Yale'), 1);
    expect(scale.normalize(scale.valueOf('Brown')), 1 / 8);
    expect(scale.normalize(scale.valueOf('Harvard')), 7 / 8);
  });

  test('has a tick named after each category on screen', () {
    final ticks = scale.ticks(2);

    expect(ticks, [0, 1, 2, 3]);
    expect(scale.tickLabels(ticks), ['Brown', 'Yale', 'MIT', 'Harvard']);
    // Zoomed on the last two.
    expect(scale.zoomed(1, 2).ticks(5), [2, 3]);
  });

  test('pans and zooms like a linear scale', () {
    final zoomed = scale.zoomed(0.5, 2);

    expect(zoomed.normalize(1.5), 0.5);
    expect(zoomed.start, 0.5);
    expect(zoomed.end, 2.5);
    expect(scale.panned(0.25).start, -1.5);
  });

  test('slides each category to its place in another order, its name too',
      () {
    final sorted = CategoryScale(['Harvard', 'MIT', 'Yale', 'Brown']);

    final halfway = scale.lerpTo(sorted, 0.5)!;

    // Brown from 0 to 3, Harvard from 3 to 0, MIT and Yale swap.
    expect(halfway.valueOf('Brown'), 1.5);
    expect(halfway.valueOf('Harvard'), 1.5);
    expect(halfway.valueOf('MIT'), 1.5);
    expect(halfway.tickLabels([1.5]), hasLength(1));
    expect(scale.lerpTo(sorted, 1)!.ticks(4), [0, 1, 2, 3]);
    expect(
      scale.lerpTo(sorted, 1)!.tickLabels([0, 1, 2, 3]),
      ['Harvard', 'MIT', 'Yale', 'Brown'],
    );
  });

  test('does not interpolate other categories', () {
    expect(scale.lerpTo(CategoryScale(['Brown', 'Yale']), 0.5), isNull);
    expect(scale.lerpTo(const LinearScale(0, 1), 0.5), isNull);
  });

  test('is the same scale for the same categories', () {
    expect(CategoryScale(['a', 'b']), CategoryScale(['a', 'b']));
    expect(CategoryScale(['a', 'b']), isNot(CategoryScale(['b', 'a'])));
  });
}
