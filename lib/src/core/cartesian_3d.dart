import 'dart:math' as math;
import 'dart:ui';

import 'cartesian.dart';
import 'core.dart';

/// Where a [Cartesian3D] is seen from: a camera turning around the box of
/// the plot, always looking at its center.
///
/// ```dart
/// Cartesian3D(x: ..., y: ..., z: ..., camera: Camera(azimuth: -30))
/// ```
final class Camera {
  const Camera({
    this.azimuth = -60,
    this.elevation = 30,
    this.zoom = 1,
    this.perspective = 0.2,
  });

  /// Straight above the plot, with x growing to the right and y upwards:
  /// how a [Cartesian] shows the same x and y.
  static const top = Camera(azimuth: -90, elevation: 90, perspective: 0);

  /// From straight below the plot to straight above it.
  static const anyElevation = (min: -90.0, max: 90.0);

  /// In degrees, where the camera is around the vertical z axis: from the x
  /// axis towards the y axis. At -90 it faces the plot from the side of the
  /// smallest y, with x growing to the right.
  final double azimuth;

  /// In degrees, between -90 and 90: how high the camera is. Level with the
  /// box at 0, straight above it at 90, below it at negative angles.
  final double elevation;

  /// How large the box looks: at 1 it fits the plot area, whatever the
  /// azimuth; at 2 it looks twice as large.
  final double zoom;

  /// How close the camera is to the box, from 0 to below 1: what is near
  /// looks bigger than what is far. At 0 there is no perspective: the edges
  /// of the box that are parallel stay parallel on screen, as in a drawing.
  final double perspective;

  /// The camera between this one (progress 0) and [other] (progress 1),
  /// turning around the box the shorter way.
  Camera lerp(Camera other, double progress) => Camera(
        azimuth: azimuth + _between(other.azimuth - azimuth) * progress,
        elevation: lerpDouble(elevation, other.elevation, progress)!,
        zoom: zoom * math.pow(other.zoom / zoom, progress),
        perspective: lerpDouble(perspective, other.perspective, progress)!,
      );

  /// This camera turned around the box by [azimuthDelta] degrees, and raised
  /// by [elevationDelta] degrees, no further than [azimuthRange], all around
  /// the box when null, and [elevationRange].
  Camera orbited(
    double azimuthDelta,
    double elevationDelta, {
    DataRange? azimuthRange,
    DataRange elevationRange = anyElevation,
  }) =>
      Camera(
        azimuth: azimuthRange == null
            ? _between(azimuth + azimuthDelta)
            : (azimuth + azimuthDelta)
                .clamp(azimuthRange.min, azimuthRange.max),
        elevation: (elevation + elevationDelta)
            .clamp(elevationRange.min, elevationRange.max),
        zoom: zoom,
        perspective: perspective,
      );

  /// This camera with the box looking [factor] times larger.
  Camera zoomed(double factor) => Camera(
        azimuth: azimuth,
        elevation: elevation,
        zoom: zoom * factor,
        perspective: perspective,
      );

  /// [angle] in degrees, between -180 and 180.
  static double _between(double angle) => (angle + 180) % 360 - 180;

  @override
  bool operator ==(Object other) =>
      other is Camera &&
      other.azimuth == azimuth &&
      other.elevation == elevation &&
      other.zoom == zoom &&
      other.perspective == perspective;

  @override
  int get hashCode => Object.hash(azimuth, elevation, zoom, perspective);

  @override
  String toString() => 'Camera(azimuth: $azimuth, elevation: $elevation, '
      'zoom: $zoom, perspective: $perspective)';
}

/// The proportions of the box of a [Cartesian3D]: its length along x, y and
/// z, relative to each other.
typedef BoxAspect = ({double x, double y, double z});

/// The x/y/z coordinate system: a box seen through a [camera], z going up.
///
/// Dragging turns the camera around the box, zooming brings it closer:
/// the scales do not change.
///
/// A [Cartesian] is the same space seen from above: x to the right, y
/// upwards, and z towards the viewer. A chart going from one to the other
/// tilts the plot into its box, or flattens the box into the plot: a
/// surface becomes the map of its colors, a 3D scatter the scatter of its x
/// and y. Marks with only x and y lie on the floor of the box.
///
/// ```dart
/// Chart(
///   coord: Cartesian3D(
///     x: LinearScale.auto(),
///     y: LinearScale.auto(),
///     z: LinearScale.auto(),
///   ),
///   axes: [Cartesian3DAxis(xTitle: 'x', yTitle: 'y', zTitle: 'z')],
///   layers: [SurfaceLayer.function((x, y) => x * y, ...)],
///   interactive: true,
/// )
/// ```
final class Cartesian3D implements Coord3D {
  Cartesian3D({
    required this.x,
    required this.y,
    required this.z,
    this.camera = const Camera(),
    this.aspect = (x: 1.0, y: 1.0, z: 0.75),
    this.azimuthRange,
    this.elevationRange = Camera.anyElevation,
  }) : _flatness = 0;

  Cartesian3D._({
    required this.x,
    required this.y,
    required this.z,
    required this.camera,
    required this.aspect,
    required this.azimuthRange,
    required this.elevationRange,
    required double flatness,
  }) : _flatness = flatness;

  final Scale x;
  final Scale y;
  final Scale z;

  final Camera camera;

  /// The proportions of the box. Its largest side matters only relative to
  /// the others: the box always fits the plot area.
  final BoxAspect aspect;

  /// The azimuths dragging can turn the [camera] to, or null for all around
  /// the box. The azimuth of [camera] is within it: a range going through
  /// 180° goes on above it, or below -180°.
  final DataRange? azimuthRange;

  /// The elevations dragging can turn the [camera] to: from 0, it never goes
  /// below the floor of the box.
  final DataRange elevationRange;

  /// How much the box is flattened into the plot of a [Cartesian], with no
  /// height, x across the width of the plot area and y across its height,
  /// instead of keeping its proportions: 1 while it is seen from above, at
  /// the start of a [Cartesian3DMorph], 0 for any other [Cartesian3D].
  final double _flatness;

  late final _view = _View(camera, aspect);

  /// This coord seen through [camera].
  Cartesian3D withCamera(Camera camera) => Cartesian3D._(
        x: x,
        y: y,
        z: z,
        camera: camera,
        aspect: aspect,
        azimuthRange: azimuthRange,
        elevationRange: elevationRange,
        flatness: _flatness,
      );

  @override
  ({Offset pixel, double depth}) project3D(
    double xValue,
    double yValue,
    double zValue,
    Rect plotArea,
  ) =>
      projectInBox(
        (x.normalize(xValue) - 0.5) * aspect.x,
        (y.normalize(yValue) - 0.5) * aspect.y,
        (z.normalize(zValue) - 0.5) * aspect.z,
        plotArea,
      );

  /// On the floor of the box.
  @override
  Offset project(double xValue, double yValue, Rect plotArea) => projectInBox(
        (x.normalize(xValue) - 0.5) * aspect.x,
        (y.normalize(yValue) - 0.5) * aspect.y,
        -aspect.z / 2,
        plotArea,
      ).pixel;

  /// Where a point of the box is seen: [boxX], [boxY] and [boxZ] go from
  /// minus half to half the [aspect] of the box along each axis, 0 at its
  /// center. Not finite when the point is behind the camera.
  ({Offset pixel, double depth}) projectInBox(
    double boxX,
    double boxY,
    double boxZ,
    Rect plotArea,
  ) {
    final view = _view;
    // Flat, the box has no height yet: it rises as the camera tilts, instead
    // of reaching out of the plot area.
    boxZ *= 1 - _flatness;
    final across = boxX * view.rightX + boxY * view.rightY;
    final up = boxX * view.upX + boxY * view.upY + boxZ * view.upZ;
    // Towards the camera.
    final near = boxX * view.backX + boxY * view.backY + boxZ * view.backZ;
    final distance = 1 - view.perspective * near;
    if (distance <= 0) return _behindCamera;
    final scale = view.scaleIn(plotArea) * camera.zoom;
    final magnified = scale / distance;
    final center = plotArea.center;
    final pixel = Offset(
      center.dx + across * magnified,
      center.dy - up * magnified,
    );
    if (_flatness == 0) return (pixel: pixel, depth: -near * scale);
    // As a Cartesian: x across the width, y across the height.
    final flat = Offset(
      center.dx + across / aspect.x * plotArea.width * camera.zoom,
      center.dy - up / aspect.y * plotArea.height * camera.zoom,
    );
    return (
      pixel: Offset.lerp(pixel, flat, _flatness)!,
      // Flat, a surface is lit evenly.
      depth: -near * scale * (1 - _flatness),
    );
  }

  @override
  double wallBehind(int axis) {
    final view = _view;
    final (scale, towardsCamera) = switch (axis) {
      0 => (x, view.backX),
      1 => (y, view.backY),
      _ => (z, view.backZ),
    };
    // The camera is on the side of the end of the axis: the wall at its
    // start is behind.
    return scale.denormalize(towardsCamera > 0 ? 0 : 1);
  }

  static const _behindCamera =
      (pixel: Offset(double.nan, double.nan), depth: double.nan);

  @override
  Coord? lerpTo(Coord other, double progress) {
    if (other is Cartesian) {
      return Cartesian3DMorph.between(other, this, 1 - progress);
    }
    if (other is! Cartesian3D) return null;
    final x = this.x.lerpTo(other.x, progress);
    final y = this.y.lerpTo(other.y, progress);
    final z = this.z.lerpTo(other.z, progress);
    if (x == null || y == null || z == null) return null;
    return Cartesian3D._(
      x: x,
      y: y,
      z: z,
      camera: camera.lerp(other.camera, progress),
      aspect: (
        x: lerpDouble(aspect.x, other.aspect.x, progress)!,
        y: lerpDouble(aspect.y, other.aspect.y, progress)!,
        z: lerpDouble(aspect.z, other.aspect.z, progress)!,
      ),
      azimuthRange: other.azimuthRange,
      elevationRange: other.elevationRange,
      flatness: lerpDouble(_flatness, other._flatness, progress)!,
    );
  }

  /// Brings the camera closer, or further: the scales do not change.
  @override
  Cartesian3D zoomed(Offset focalPoint, double factor, Rect plotArea) =>
      withCamera(camera.zoomed(factor));

  /// Turns the camera around the box: dragging to the right turns the box
  /// to the right, dragging down tilts its top towards the viewer.
  @override
  Cartesian3D panned(Offset from, Offset to, Rect plotArea) {
    final drag = to - from;
    return withCamera(
      camera.orbited(
        -drag.dx * _degreesPerPixel,
        drag.dy * _degreesPerPixel,
        azimuthRange: azimuthRange,
        elevationRange: elevationRange,
      ),
    );
  }

  static const _degreesPerPixel = 0.4;

  @override
  Cartesian3D fitToData(
    DataRange? xRange,
    DataRange? yRange, [
    DataRange? zRange,
  ]) =>
      Cartesian3D._(
        x: x.fitToData(xRange),
        y: y.fitToData(yRange),
        z: z.fitToData(zRange),
        camera: camera,
        aspect: aspect,
        azimuthRange: azimuthRange,
        elevationRange: elevationRange,
        flatness: _flatness,
      );

  @override
  Path? clip(Rect plotArea) => null;

  @override
  bool get preservesStraightLines => true;

  @override
  bool operator ==(Object other) =>
      other is Cartesian3D &&
      other.x == x &&
      other.y == y &&
      other.z == z &&
      other.camera == camera &&
      other.aspect == aspect &&
      other.azimuthRange == azimuthRange &&
      other.elevationRange == elevationRange &&
      other._flatness == _flatness;

  @override
  int get hashCode => Object.hash(
        x,
        y,
        z,
        camera,
        aspect,
        azimuthRange,
        elevationRange,
        _flatness,
      );

  @override
  String toString() => 'Cartesian3D(x: $x, y: $y, z: $z, camera: $camera)';
}

/// The directions of the screen in the box, for a camera: worked out once
/// per coord, not once per point.
final class _View {
  _View(Camera camera, BoxAspect aspect)
      : this._turned(
          camera.azimuth,
          camera.elevation,
          camera.perspective / _radius(aspect),
          aspect,
          fit: true,
        );

  _View._turned(
    double azimuthDegrees,
    double elevationDegrees,
    this.perspective,
    BoxAspect aspect, {
    required bool fit,
  }) {
    final azimuth = azimuthDegrees * math.pi / 180;
    final elevation = elevationDegrees * math.pi / 180;
    final (sinAzimuth, cosAzimuth) = (math.sin(azimuth), math.cos(azimuth));
    final (sinElevation, cosElevation) =
        (math.sin(elevation), math.cos(elevation));
    rightX = -sinAzimuth;
    rightY = cosAzimuth;
    backX = cosElevation * cosAzimuth;
    backY = cosElevation * sinAzimuth;
    backZ = sinElevation;
    // back × right.
    upX = -backZ * rightY;
    upY = backZ * rightX;
    upZ = backX * rightY - backY * rightX;
    if (fit) _fit(elevationDegrees, aspect);
  }

  late final double rightX, rightY;
  late final double upX, upY, upZ;
  late final double backX, backY, backZ;

  /// How much a point gets closer to the camera per unit towards it.
  final double perspective;

  /// How far the corners of the box reach on screen from its center, across
  /// and up, in units of the box, at most whatever the azimuth.
  late final double _halfWidth, _halfHeight;

  /// Turns the camera all around the box at [elevation], to find how far
  /// its corners reach: the nearest ones look larger.
  void _fit(double elevation, BoxAspect aspect) {
    var (halfWidth, halfHeight) = (0.0, 0.0);
    for (var azimuth = 0.0; azimuth < 360; azimuth += _fitStep) {
      final view = _View._turned(
        azimuth,
        elevation,
        perspective,
        aspect,
        fit: false,
      );
      for (final x in [-aspect.x / 2, aspect.x / 2]) {
        for (final y in [-aspect.y / 2, aspect.y / 2]) {
          for (final z in [-aspect.z / 2, aspect.z / 2]) {
            final near = x * view.backX + y * view.backY + z * view.backZ;
            final magnified = 1 / (1 - perspective * near);
            final across = x * view.rightX + y * view.rightY;
            final up = x * view.upX + y * view.upY + z * view.upZ;
            halfWidth = math.max(halfWidth, (across * magnified).abs());
            halfHeight = math.max(halfHeight, (up * magnified).abs());
          }
        }
      }
    }
    // Between two steps, a corner may reach a hair further.
    _halfWidth = halfWidth * _fitMargin;
    _halfHeight = halfHeight * _fitMargin;
  }

  static const _fitStep = 2.0;
  static const _fitMargin = 1.002;

  /// Pixels per unit of the box, for the box to fit [plotArea]: the same
  /// whatever the azimuth, so that it does not grow and shrink as it turns.
  double scaleIn(Rect plotArea) => math.min(
        plotArea.width / 2 / _halfWidth,
        plotArea.height / 2 / _halfHeight,
      );

  /// From the center of the box to its corners.
  static double _radius(BoxAspect aspect) =>
      math.sqrt(
          aspect.x * aspect.x + aspect.y * aspect.y + aspect.z * aspect.z) /
      2;
}

/// A [Cartesian] tilting into a [Cartesian3D]: the plot, seen from above,
/// turns into the box seen by the camera of [cartesian3D].
///
/// At [progress] 0 it is exactly [cartesian]: the box is seen from above,
/// fitted to the plot area as the Cartesian fits its plot. As it grows, the
/// camera turns to its place, and the box takes its own proportions: the
/// map of the colors of a surface rises into hills, the points of a scatter
/// spread out in depth.
///
/// [Cartesian.lerpTo] and [Cartesian3D.lerpTo] create it: a chart going from
/// one to the other uses it without anything to set up.
final class Cartesian3DMorph implements CoordMorph, Coord3D {
  Cartesian3DMorph._(this.cartesian, this.cartesian3D, this.progress, this._on);

  /// The morph at [progress], or null when the scales of [cartesian] cannot
  /// be interpolated with those of [cartesian3D], like a linear and a
  /// logarithmic one.
  static Cartesian3DMorph? between(
    Cartesian cartesian,
    Cartesian3D cartesian3D,
    double progress,
  ) {
    final seenFromAbove = Cartesian3D._(
      x: cartesian.x,
      y: cartesian.y,
      z: cartesian3D.z,
      camera: Camera.top,
      aspect: cartesian3D.aspect,
      azimuthRange: cartesian3D.azimuthRange,
      elevationRange: cartesian3D.elevationRange,
      flatness: 1,
    );
    final on = seenFromAbove.lerpTo(cartesian3D, progress);
    if (on is! Cartesian3D) return null;
    return Cartesian3DMorph._(cartesian, cartesian3D, progress, on);
  }

  final Cartesian cartesian;
  final Cartesian3D cartesian3D;

  /// The box as it is seen at [progress].
  final Cartesian3D _on;

  /// From 0 ([cartesian]) to 1 ([cartesian3D]), whichever way the chart
  /// goes.
  @override
  final double progress;

  @override
  Cartesian get from => cartesian;

  @override
  Cartesian3D get to => cartesian3D;

  @override
  Offset project(double xValue, double yValue, Rect plotArea) =>
      _on.project(xValue, yValue, plotArea);

  @override
  ({Offset pixel, double depth}) project3D(
    double xValue,
    double yValue,
    double zValue,
    Rect plotArea,
  ) =>
      _on.project3D(xValue, yValue, zValue, plotArea);

  @override
  double wallBehind(int axis) => _on.wallBehind(axis);

  @override
  Path? clip(Rect plotArea) => null;

  @override
  bool get preservesStraightLines => true;

  /// Keeps tilting from where it is, so that an interrupted transition goes
  /// back smoothly.
  @override
  Coord? lerpTo(Coord other, double progress) {
    final target = switch (other) {
      Cartesian() => between(other, cartesian3D, 0),
      Cartesian3D() => between(cartesian, other, 1),
      Cartesian3DMorph() => other,
      _ => null,
    };
    if (target == null) return null;
    final lerpedCartesian = cartesian.lerpTo(target.cartesian, progress);
    final lerpedCartesian3D = cartesian3D.lerpTo(target.cartesian3D, progress);
    if (lerpedCartesian is! Cartesian || lerpedCartesian3D is! Cartesian3D) {
      return null;
    }
    return between(
      lerpedCartesian,
      lerpedCartesian3D,
      lerpDouble(this.progress, target.progress, progress)!,
    );
  }

  /// A gesture applies to the coord the chart looks most like.
  @override
  Coord zoomed(Offset focalPoint, double factor, Rect plotArea) =>
      progress < 0.5
          ? cartesian.zoomed(focalPoint, factor, plotArea)
          : cartesian3D.zoomed(focalPoint, factor, plotArea);

  @override
  Coord panned(Offset from, Offset to, Rect plotArea) => progress < 0.5
      ? cartesian.panned(from, to, plotArea)
      : cartesian3D.panned(from, to, plotArea);

  @override
  Coord fitToData(
    DataRange? firstAxis,
    DataRange? secondAxis, [
    DataRange? thirdAxis,
  ]) =>
      between(
        cartesian.fitToData(firstAxis, secondAxis),
        cartesian3D.fitToData(firstAxis, secondAxis, thirdAxis),
        progress,
      ) ??
      cartesian3D.fitToData(firstAxis, secondAxis, thirdAxis);

  @override
  String toString() =>
      'Cartesian3DMorph($cartesian, $cartesian3D, progress: $progress)';
}
