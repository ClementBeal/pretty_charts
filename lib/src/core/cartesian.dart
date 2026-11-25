import 'dart:ui';

import 'core.dart';

/// The usual x/y coordinate system: x grows to the right, y grows upwards.
final class Cartesian implements Coord {
  const Cartesian({required this.x, required this.y});

  final Scale x;
  final Scale y;

  @override
  Offset project(double xValue, double yValue, Rect plotArea) => Offset(
        plotArea.left + x.normalize(xValue) * plotArea.width,
        // Screen y grows downwards, data y grows upwards.
        plotArea.bottom - y.normalize(yValue) * plotArea.height,
      );
}
