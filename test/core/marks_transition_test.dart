import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/src/core/core.dart';
import 'package:pretty_charts/src/core/marks_transition.dart';

void main() {
  const black = Color(0xFF000000);
  const white = Color(0xFFFFFFFF);

  PointsMark points(Object key, List<double> positions,
          {Color color = black, double radius = 4}) =>
      PointsMark(
        key: key,
        positions: Float64List.fromList(positions),
        color: color,
        radius: radius,
      );

  group('lerpMark', () {
    test('moves points halfway at progress 0.5', () {
      final from = points('a', [0, 0, 10, 10], color: black, radius: 2);
      final to = points('a', [10, 20, 30, 40], color: white, radius: 6);

      final halfway = lerpMark(from, to, 0.5) as PointsMark;

      expect(halfway.positions, [5, 10, 20, 25]);
      expect(halfway.color, Color.lerp(black, white, 0.5));
      expect(halfway.radius, 4);
    });

    test('moves a line halfway at progress 0.5', () {
      final from = PathMark(
        key: 'a',
        points: Float64List.fromList([0, 0, 10, 0]),
        color: black,
        strokeWidth: 1,
      );
      final to = PathMark(
        key: 'a',
        points: Float64List.fromList([0, 10, 10, 10]),
        color: black,
        strokeWidth: 3,
      );

      final halfway = lerpMark(from, to, 0.5) as PathMark;

      expect(halfway.points, [0, 5, 10, 5]);
      expect(halfway.strokeWidth, 2);
    });

    test('moves bars halfway at progress 0.5', () {
      final from = RectsMark(
        key: 'a',
        corners: Float64List.fromList([0, 0, 1, 10]),
        color: black,
      );
      final to = RectsMark(
        key: 'a',
        corners: Float64List.fromList([0, 0, 1, 20]),
        color: white,
      );

      final halfway = lerpMark(from, to, 0.5) as RectsMark;

      expect(halfway.corners, [0, 0, 1, 15]);
      expect(halfway.color, Color.lerp(black, white, 0.5));
    });

    test('jumps to the new mark when the number of points differs', () {
      final from = points('a', [0, 0]);
      final to = points('a', [10, 10, 20, 20]);

      expect(lerpMark(from, to, 0.5), same(to));
    });

    test('jumps to the new mark when the types differ', () {
      final from = points('a', [0, 0, 10, 10]);
      final to = PathMark(
        key: 'a',
        points: Float64List.fromList([0, 0, 10, 10]),
        color: black,
      );

      expect(lerpMark(from, to, 0.5), same(to));
    });
  });

  group('MarksTransition', () {
    test('interpolates the old and new marks that share a key', () {
      final transition = MarksTransition(
        [
          points('b', [0, 0]),
          points('a', [100, 100]),
        ],
        [
          points('a', [200, 200]),
          points('b', [10, 10]),
        ],
      );

      final halfway = transition.at(0.5).cast<PointsMark>();

      expect(halfway[0].positions, [150, 150]);
      expect(halfway[1].positions, [5, 5]);
    });

    test('fades a removed mark out, under the others', () {
      final transition = MarksTransition(
        [
          points('removed', [0, 0])
        ],
        [
          points('added', [1, 1])
        ],
      );

      final halfway = transition.at(0.5).cast<PointsMark>();

      expect(halfway.map((mark) => mark.key), ['removed', 'added']);
      expect(halfway[0].color.a, closeTo(0.5, 0.01));
    });

    test('fades a new mark in', () {
      final transition = MarksTransition(
        [],
        [
          points('added', [1, 1])
        ],
      );

      final start = transition.at(0).single as PointsMark;
      final halfway = transition.at(0.5).single as PointsMark;

      expect(start.color.a, 0);
      expect(halfway.color.a, closeTo(0.5, 0.01));
      expect(halfway.positions, [1, 1]);
    });

    test('cross-fades points whose number changed', () {
      final transition = MarksTransition(
        [
          points('samples', [0, 0])
        ],
        [
          points('samples', [1, 1, 2, 2])
        ],
      );

      final halfway = transition.at(0.25).cast<PointsMark>();

      expect(halfway.map((mark) => mark.positions.length), [2, 4]);
      expect(halfway[0].color.a, closeTo(0.75, 0.01));
      expect(halfway[1].color.a, closeTo(0.25, 0.01));
    });

    test('returns the new marks themselves once finished', () {
      final to = [
        points('a', [1, 1]),
      ];
      final transition = MarksTransition([
        points('a', [0, 0]),
      ], to);

      expect(transition.at(1), same(to));
    });
  });

  group('lines with different numbers of points', () {
    PathMark line(List<double> points) => PathMark(
          key: 'line',
          points: Float64List.fromList(points),
          color: black,
        );

    test('start from the old line, extra points spread on its segments', () {
      final transition = MarksTransition(
        [
          line([0, 0, 10, 10])
        ],
        [
          line([0, 0, 1, 1, 2, 2, 3, 3, 4, 4])
        ],
      );

      final start = transition.at(0).single as PathMark;

      expect(start.points, [0, 0, 2.5, 2.5, 5, 5, 7.5, 7.5, 10, 10]);
    });

    test('end exactly on the new line', () {
      final to = line([0, 0, 10, 10]);
      final transition = MarksTransition(
        [
          line([0, 0, 1, 1, 2, 2, 3, 3, 4, 4])
        ],
        [to],
      );

      expect(transition.at(1).single, same(to));
    });

    test('move halfway at progress 0.5', () {
      final transition = MarksTransition(
        [
          line([0, 0, 10, 0])
        ],
        [
          line([0, 10, 5, 10, 10, 10])
        ],
      );

      final halfway = transition.at(0.5).single as PathMark;

      expect(halfway.points, [0, 5, 5, 5, 10, 5]);
    });
  });

  group('densify', () {
    test('keeps every original point', () {
      final densified = densify(
        Float64List.fromList([0, 0, 10, 0, 10, 10]),
        6,
      );

      // 2 segments, 3 extra points: 2 on the first one, 1 on the second.
      expect(densified, [
        0, 0, //
        closeTo(10 / 3, 1e-9), 0, //
        closeTo(20 / 3, 1e-9), 0, //
        10, 0, //
        10, 5, //
        10, 10,
      ]);
    });

    test('repeats a single point', () {
      expect(densify(Float64List.fromList([3, 4]), 3), [3, 4, 3, 4, 3, 4]);
    });
  });
}
