import 'dart:ui';

import 'cartesian_3d.dart';
import 'cartesian_polar_morph.dart';
import 'core.dart';
import 'polar.dart';

/// The usual x/y coordinate system: x grows to the right, y grows upwards.
final class Cartesian implements Coord {
  const Cartesian({required this.x, required this.y});

  final Scale x;
  final Scale y;

  @override
  Offset project(double xValue, double yValue, Rect plotArea) =>
      Offset(xToPixel(xValue, plotArea), yToPixel(yValue, plotArea));

  double xToPixel(double xValue, Rect plotArea) =>
      plotArea.left + x.normalize(xValue) * plotArea.width;

  // Screen y grows downwards, data y grows upwards.
  double yToPixel(double yValue, Rect plotArea) =>
      plotArea.bottom - y.normalize(yValue) * plotArea.height;

  @override
  Coord? lerpTo(Coord other, double progress) {
    if (other is Polar) return CartesianPolarMorph(this, other, progress);
    if (other is Cartesian3D) {
      return Cartesian3DMorph.between(this, other, progress);
    }
    if (other is! Cartesian) return null;
    final x = this.x.lerpTo(other.x, progress);
    final y = this.y.lerpTo(other.y, progress);
    if (x == null || y == null) return null;
    return Cartesian(x: x, y: y);
  }

  @override
  Cartesian zoomed(Offset focalPoint, double factor, Rect plotArea) =>
      Cartesian(
        x: x.zoomed((focalPoint.dx - plotArea.left) / plotArea.width, factor),
        y: y.zoomed(
            (plotArea.bottom - focalPoint.dy) / plotArea.height, factor),
      );

  @override
  Cartesian panned(Offset from, Offset to, Rect plotArea) {
    final delta = to - from;
    return Cartesian(
      x: x.panned(delta.dx / plotArea.width),
      // Dragging down moves the content down, towards smaller y values.
      y: y.panned(-delta.dy / plotArea.height),
    );
  }

  @override
  Cartesian fitToData(DataRange? xRange, DataRange? yRange, [DataRange? _]) =>
      Cartesian(x: x.fitToData(xRange), y: y.fitToData(yRange));

  @override
  Path? clip(Rect plotArea) => null;

  @override
  bool get preservesStraightLines => true;

  @override
  bool operator ==(Object other) =>
      other is Cartesian && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'Cartesian(x: $x, y: $y)';
}
