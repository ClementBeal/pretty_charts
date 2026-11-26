import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/rendering.dart';

import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';
import 'package:pretty_charts/src/core/marks_transition.dart';

void main() {
  const plotArea = Rect.fromLTWH(20, 10, 400, 300);
  Cartesian3D box([Camera camera = const Camera()]) => Cartesian3D(
        x: const LinearScale(0, 10),
        y: const LinearScale(0, 10),
        z: const LinearScale(0, 10),
        camera: camera,
      );

  group('Camera', () {
    test('turns the shorter way round', () {
      final halfway = const Camera(azimuth: 170)
          .lerp(const Camera(azimuth: -170), 0.5)
          .azimuth;
      expect(halfway.abs(), moreOrLessEquals(180));
    });

    test('goes no higher than straight above', () {
      expect(const Camera(elevation: 80).orbited(0, 30).elevation, 90);
      expect(const Camera(elevation: -80).orbited(0, -30).elevation, -90);
    });
  });

  group('Cartesian3D', () {
    test('fits the box in the plot area, whatever the camera', () {
      for (final azimuth in [-180.0, -120.0, -60.0, 0.0, 45.0, 90.0]) {
        for (final elevation in [-90.0, -30.0, 0.0, 30.0, 60.0, 90.0]) {
          final coord = box(Camera(azimuth: azimuth, elevation: elevation));
          for (final x in [0.0, 10.0]) {
            for (final y in [0.0, 10.0]) {
              for (final z in [0.0, 10.0]) {
                final pixel = coord.project3D(x, y, z, plotArea).pixel;
                expect(
                  plotArea.inflate(1e-6).contains(pixel),
                  isTrue,
                  reason: '($x, $y, $z) at $azimuth°, $elevation°: $pixel',
                );
              }
            }
          }
        }
      }
    });

    test('puts what faces the camera in front', () {
      // At -60°, the camera is on the side of the largest x and the
      // smallest y, above.
      final coord = box();
      final near = coord.project3D(10, 0, 10, plotArea).depth;
      final far = coord.project3D(0, 10, 0, plotArea).depth;
      expect(near, lessThan(far));
    });

    test('puts the marks with two values on its floor', () {
      final coord = box();
      expect(
        coord.project(3, 7, plotArea),
        coord.project3D(3, 7, 0, plotArea).pixel,
      );
    });

    test('dragging turns the camera, zooming brings it closer', () {
      final coord = box();
      final dragged = coord.panned(
        const Offset(100, 100),
        const Offset(150, 80),
        plotArea,
      );
      // To the right: the box turns to the right, the camera to the left.
      expect(dragged.camera.azimuth, lessThan(coord.camera.azimuth));
      // Up: the camera goes down.
      expect(dragged.camera.elevation, lessThan(coord.camera.elevation));
      expect(dragged.x, coord.x);

      expect(coord.zoomed(Offset.zero, 2, plotArea).camera.zoom, 2);
    });

    test('casts the shadows on the walls the camera sees behind', () {
      // At -60°, the camera is on the side of the largest x and the
      // smallest y, above.
      final coord = box();
      expect(
        [for (var axis = 0; axis < 3; axis++) coord.wallBehind(axis)],
        [0, 10, 0],
      );
      final below = box(const Camera(azimuth: 120, elevation: -30));
      expect(
        [for (var axis = 0; axis < 3; axis++) below.wallBehind(axis)],
        [10, 0, 10],
      );
    });

    test('fits its three scales to the data', () {
      final fitted = Cartesian3D(
        x: LinearScale.auto(),
        y: LinearScale.auto(),
        z: LinearScale.auto(),
      ).fitToData(
        (min: 0, max: 1),
        (min: 0, max: 1),
        (min: 100, max: 200),
      );
      expect(fitted.z.normalize(100), greaterThanOrEqualTo(0));
      expect(fitted.z.normalize(200), lessThanOrEqualTo(1));
    });
  });

  group('Cartesian3DMorph', () {
    const cartesian = Cartesian(
      x: LinearScale(0, 10),
      y: LinearScale(0, 10),
    );

    test('starts exactly as the Cartesian, whatever z', () {
      final morph = cartesian.lerpTo(box(), 0)! as Cartesian3DMorph;
      for (final z in [0.0, 5.0, 10.0]) {
        expect(
          morph.project3D(2, 8, z, plotArea).pixel,
          offsetMoreOrLessEquals(cartesian.project(2, 8, plotArea)),
        );
      }
      expect(
        morph.project(2, 8, plotArea),
        offsetMoreOrLessEquals(cartesian.project(2, 8, plotArea)),
      );
    });

    test('ends exactly as the Cartesian3D', () {
      final coord = box();
      final morph = cartesian.lerpTo(coord, 1)! as Cartesian3DMorph;
      expect(
        morph.project3D(2, 8, 4, plotArea).pixel,
        offsetMoreOrLessEquals(coord.project3D(2, 8, 4, plotArea).pixel),
      );
    });

    test('goes back the same way', () {
      final coord = box();
      final forth = cartesian.lerpTo(coord, 0.3)! as Cartesian3DMorph;
      final back = coord.lerpTo(cartesian, 0.7)! as Cartesian3DMorph;
      expect(
        back.project3D(2, 8, 4, plotArea).pixel,
        offsetMoreOrLessEquals(forth.project3D(2, 8, 4, plotArea).pixel),
      );
    });

    test('is found by the axes of both coords', () {
      final morph = cartesian.lerpTo(box(), 0.25)!;
      expect(findCoords<Cartesian>(morph).single.opacity, 0.75);
      expect(findCoords<Cartesian3D>(morph).single.opacity, 0.25);
    });
  });

  group('SurfaceLayer', () {
    test('with contours, has lines at round heights between its ends', () {
      const layer = SurfaceLayer(
        key: 's',
        values: [0, 3, 7, 10],
        columns: 2,
        x: (min: 0, max: 1),
        y: (min: 0, max: 1),
        contours: true,
        levelCount: 5,
      );
      expect(layer.contourLevels, [2, 4, 6, 8]);
      expect((layer.build().single as SurfaceMark).levels, [2, 4, 6, 8]);
    });
  });

  group('3D marks', () {
    const red = Color(0xFFFF0000);
    Points3DMark points(List<double> positions) => Points3DMark(
          key: 'points',
          positions: Float64List.fromList(positions),
          color: red,
        );

    test('move to marks of the same kind with as many points', () {
      final halfway = MarksTransition(
        [
          points([0, 0, 0])
        ],
        [
          points([2, 4, 6])
        ],
      ).at(0.5).single as Points3DMark;
      expect(halfway.positions, [1, 2, 3]);
    });

    test('fade into marks with another number of points', () {
      final halfway = MarksTransition(
        [
          points([0, 0, 0])
        ],
        [
          points([2, 4, 6, 1, 1, 1])
        ],
      ).at(0.5);
      expect(halfway, hasLength(2));
      expect(
          [for (final mark in halfway) (mark as Mark3D).opacity], [0.5, 0.5]);
    });
  });

  group('Chart', () {
    const red = Color(0xFFFF0000);

    /// A 400×300 chart of a point at (5, 5, 10), above a surface at z = 0.
    Widget chart({required ValueChanged<ChartHit?> onSelected}) =>
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 400,
              height: 300,
              child: Chart(
                coord: box(),
                layers: const [
                  SurfaceLayer(
                    key: 'floor',
                    values: [0, 0, 0, 0],
                    columns: 2,
                    x: (min: 0, max: 10),
                    y: (min: 0, max: 10),
                  ),
                  Scatter3DLayer(
                    key: 'point',
                    x: [5],
                    y: [5],
                    z: [10],
                    color: red,
                  ),
                ],
                onSelected: onSelected,
              ),
            ),
          ),
        );

    testWidgets('points at the item in front', (tester) async {
      ChartHit? selected;
      await tester.pumpWidget(chart(onSelected: (hit) => selected = hit));
      const area = Rect.fromLTWH(0, 0, 400, 300);
      final pointPixel = box().project3D(5, 5, 10, area).pixel;

      await tester.tapAt(pointPixel);
      expect(selected?.layerKey, 'point');
      expect(selected?.z, 10);

      // The surface, under the point, at its corner nearest the pointer.
      final cornerPixel = box().project3D(10, 0, 0, area).pixel;
      await tester.tapAt(Offset.lerp(cornerPixel, pointPixel, 0.1)!);
      expect(selected?.layerKey, 'floor');
      expect((selected?.x, selected?.y, selected?.z), (10, 0, 0));
    });

    testWidgets('hides the part of a line behind a surface', (tester) async {
      // A flat surface at z = 5, and a single segment from below it to above
      // it: its lower half is hidden, its upper half shows.
      const area = Rect.fromLTWH(0, 0, 400, 300);
      final key = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 400,
                height: 300,
                child: Chart(
                  coord: box(),
                  layers: const [
                    SurfaceLayer(
                      key: 'floor',
                      values: [5, 5, 5, 5],
                      columns: 2,
                      x: (min: 0, max: 10),
                      y: (min: 0, max: 10),
                      colorScale: ColorScale([Color(0xFF0000FF)]),
                    ),
                    Line3DLayer(
                      key: 'line',
                      x: [5, 5],
                      y: [5, 5],
                      z: [0, 10],
                      color: red,
                      strokeWidth: 6,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final pixels = (await tester.runAsync(() async {
        final image = await boundary.toImage();
        return (await image.toByteData())!;
      }))!;
      bool isRed(double x, double y, double z) {
        final pixel = box().project3D(x, y, z, area).pixel;
        final offset = (pixel.dy.round() * 400 + pixel.dx.round()) * 4;
        return pixels.getUint8(offset) > 200 &&
            pixels.getUint8(offset + 2) < 50;
      }

      expect(isRed(5, 5, 3.5), isFalse, reason: 'below the surface');
      expect(isRed(5, 5, 9), isTrue, reason: 'above the surface');
    });

    testWidgets('zoomed in, draws the marks as far as the walls go', (
      tester,
    ) async {
      // Zoomed in, the box reaches beyond the plot area, into the room
      // left for the axes.
      final coord = box(const Camera(zoom: 2));
      final key = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 400,
                height: 300,
                child: Chart(
                  coord: coord,
                  axes: const [Cartesian3DAxis(xTitle: 'x', zTitle: 'z')],
                  layers: const [
                    Line3DLayer(
                      key: 'line',
                      x: [0, 10],
                      y: [10, 10],
                      z: [5, 5],
                      color: red,
                      strokeWidth: 6,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final plotArea =
          tester.renderObject<RenderChart>(find.byType(Chart)).plotArea;
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final pixels = (await tester.runAsync(() async {
        final image = await boundary.toImage();
        return (await image.toByteData())!;
      }))!;
      // Where the line leaves the plot area, and goes on in the margin.
      final inMargin = [
        for (var x = 0.0; x <= 10; x += 0.25)
          coord.project3D(x, 10, 5, plotArea).pixel,
      ].where(
        (pixel) =>
            !plotArea.contains(pixel) &&
            const Rect.fromLTWH(2, 2, 396, 296).contains(pixel),
      );
      expect(inMargin, isNotEmpty);
      for (final pixel in inMargin) {
        final offset = (pixel.dy.round() * 400 + pixel.dx.round()) * 4;
        expect(pixels.getUint8(offset), greaterThan(200), reason: '$pixel');
        expect(pixels.getUint8(offset + 2), lessThan(50), reason: '$pixel');
      }
    });

    testWidgets('casts the shadow of a point on the floor', (tester) async {
      const area = Rect.fromLTWH(0, 0, 400, 300);
      final key = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: Align(
            alignment: Alignment.topLeft,
            child: RepaintBoundary(
              key: key,
              child: SizedBox(
                width: 400,
                height: 300,
                child: Chart(
                  coord: box(),
                  layers: const [
                    Scatter3DLayer(
                      key: 'point',
                      x: [5],
                      y: [5],
                      z: [8],
                      color: red,
                      radius: 8,
                      shadows: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final pixels = (await tester.runAsync(() async {
        final image = await boundary.toImage();
        return (await image.toByteData())!;
      }))!;
      final shadow = box().project3D(5, 5, 0, area).pixel;
      final offset = (shadow.dy.round() * 400 + shadow.dx.round()) * 4;
      // Red, faded: some red, no green.
      expect(pixels.getUint8(offset + 3), inInclusiveRange(1, 254));
      expect(pixels.getUint8(offset + 1), 0);
    });

    testWidgets('rotates when dragged', (tester) async {
      final controller = ChartController();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: 400,
            height: 300,
            child: Chart(
              coord: box(),
              layers: const [
                Scatter3DLayer(key: 'p', x: [5], y: [5], z: [5], color: red),
              ],
              controller: controller,
              interactive: true,
            ),
          ),
        ),
      );
      await tester.drag(
        find.byType(Chart),
        const Offset(100, 0),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump(kDoubleTapTimeout);
      final view = controller.view! as Cartesian3D;
      expect(view.camera.azimuth, lessThan(const Camera().azimuth));
      expect(view.x, const LinearScale(0, 10));
    });
  });
}
