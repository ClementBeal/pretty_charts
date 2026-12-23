import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pretty_charts/pretty_charts.dart';

void main() {
  const blue = Color(0xFF0000FF);

  testWidgets('the crosshair follows the mouse inside the plot area',
      (tester) async {
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 200,
            height: 100,
            child: Chart(
              coord: Cartesian(x: LinearScale(0, 10), y: LinearScale(0, 10)),
              layers: [],
              crosshairColor: blue,
            ),
          ),
        ),
      ),
    );
    final crosshair = find.byWidgetPredicate(
      (widget) =>
          widget is CustomPaint &&
          widget.painter.runtimeType.toString() == '_CrosshairPainter',
    );
    expect(tester.renderObject(crosshair), isNot(paints..line()));

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(const Offset(60, 40));
    await tester.pump();
    expect(
      tester.renderObject(crosshair),
      paints
        ..line(p1: const Offset(60, 0), p2: const Offset(60, 100), color: blue)
        ..line(p1: const Offset(0, 40), p2: const Offset(200, 40), color: blue),
    );

    await mouse.moveTo(const Offset(300, 40));
    await tester.pump();
    expect(tester.renderObject(crosshair), isNot(paints..line()));
    await mouse.removePointer();
  });
}
