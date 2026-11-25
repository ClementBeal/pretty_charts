import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'core.dart';
import 'marks_transition.dart';

/// How the chart animates when its layers change.
final class ChartTransition {
  const ChartTransition({
    this.duration = const Duration(milliseconds: 400),
    this.curve = Curves.easeInOut,
  });

  final Duration duration;
  final Curve curve;

  /// Changes are shown immediately.
  static const none = ChartTransition(duration: Duration.zero);
}

/// Draws [layers] in [coord], filling the space given by its parent.
///
/// When the layers change, the marks move from their old place to the new one
/// following [transition].
///
/// ```dart
/// Chart(
///   coord: Cartesian(x: LinearScale(1990, 2000), y: LinearScale(60, 90)),
///   axes: [CartesianAxis.bottom(), CartesianAxis.left()],
///   layers: [LineLayer(...), ScatterLayer(...)],
/// )
/// ```
class Chart extends StatefulWidget {
  const Chart({
    super.key,
    required this.coord,
    this.axes = const [],
    required this.layers,
    this.transition = const ChartTransition(),
  });

  final Coord coord;

  /// Drawn around the plot area. Without axes, the plot fills the whole chart.
  final List<ChartAxis> axes;

  /// Drawn in order: the last one is on top.
  final List<ChartLayer> layers;

  final ChartTransition transition;

  @override
  State<Chart> createState() => _ChartState();
}

/// Only owns the animation clock, which a render object cannot create. The
/// animation itself is driven by [RenderChart], without rebuilding widgets.
class _ChartState extends State<Chart> with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: widget.transition.duration,
    // Nothing to animate on the first frame.
    value: 1,
  );

  @override
  void didUpdateWidget(Chart oldWidget) {
    super.didUpdateWidget(oldWidget);
    _animation.duration = widget.transition.duration;
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _ChartRenderObjectWidget(
        coord: widget.coord,
        axes: widget.axes,
        layers: widget.layers,
        animation: _animation,
        curve: widget.transition.curve,
      );
}

class _ChartRenderObjectWidget extends LeafRenderObjectWidget {
  const _ChartRenderObjectWidget({
    required this.coord,
    required this.axes,
    required this.layers,
    required this.animation,
    required this.curve,
  });

  final Coord coord;
  final List<ChartAxis> axes;
  final List<ChartLayer> layers;
  final AnimationController animation;
  final Curve curve;

  @override
  RenderChart createRenderObject(BuildContext context) => RenderChart(
        coord: coord,
        axes: axes,
        layers: layers,
        animation: animation,
        curve: curve,
      );

  @override
  void updateRenderObject(BuildContext context, RenderChart renderObject) {
    renderObject
      ..coord = coord
      ..axes = axes
      ..curve = curve
      ..layers = layers;
  }
}

/// Builds the marks of the layers once, then projects and paints them.
///
/// Marks are rebuilt only when the layers change, not on every paint. The plot
/// area is computed during layout: the chart's size minus the room the axes
/// need.
///
/// When the layers change, a [MarksTransition] goes from the marks currently
/// on screen to the new ones, and each tick of [animation] repaints the
/// interpolated marks.
class RenderChart extends RenderBox {
  RenderChart({
    required Coord coord,
    required List<ChartAxis> axes,
    required List<ChartLayer> layers,
    required AnimationController animation,
    required Curve curve,
  })  : _coord = coord,
        _axes = axes,
        _layers = layers,
        _animation = animation,
        _curve = curve {
    final marks = _buildMarks(layers);
    _transition = MarksTransition.none(marks);
    _marksOnScreen = marks;
  }

  Coord _coord;
  set coord(Coord value) {
    if (value == _coord) return;
    _coord = value;
    // New scales mean new tick labels, which may need more or less room.
    markNeedsLayout();
  }

  List<ChartAxis> _axes;
  set axes(List<ChartAxis> value) {
    if (listEquals(value, _axes)) return;
    _axes = value;
    markNeedsLayout();
  }

  final AnimationController _animation;

  Curve _curve;
  set curve(Curve value) {
    if (value == _curve) return;
    _curve = value;
    markNeedsPaint();
  }

  List<ChartLayer> _layers;
  late MarksTransition _transition;

  /// The marks of the last paint. A new transition starts from them, so that
  /// interrupting a transition does not make the marks jump.
  late List<Mark> _marksOnScreen;

  set layers(List<ChartLayer> value) {
    if (listEquals(value, _layers)) return;
    _layers = value;
    _transition = MarksTransition(_marksOnScreen, _buildMarks(value));
    _animation.forward(from: 0);
    markNeedsPaint();
  }

  static List<Mark> _buildMarks(List<ChartLayer> layers) =>
      [for (final layer in layers) ...layer.build()];

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    assert(
      constraints.hasBoundedWidth && constraints.hasBoundedHeight,
      'Chart needs a bounded size: wrap it in a SizedBox, an Expanded…',
    );
    return constraints.biggest;
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _animation.removeListener(markNeedsPaint);
    super.detach();
  }

  /// Where the layers are drawn, relative to the chart's top left corner.
  Rect _plotArea = Rect.zero;

  @override
  void performLayout() {
    var margins = EdgeInsets.zero;
    for (final axis in _axes) {
      final needed = axis.measure(_coord);
      // Axes share the corners: the bottom axis and the left axis both need
      // room in the bottom left corner, but the same room.
      margins = EdgeInsets.fromLTRB(
        math.max(margins.left, needed.left),
        math.max(margins.top, needed.top),
        math.max(margins.right, needed.right),
        math.max(margins.bottom, needed.bottom),
      );
    }
    _plotArea = margins.deflateRect(Offset.zero & size);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final plotArea = _plotArea.shift(offset);
    // The chart is too small to leave any room for the plot.
    if (plotArea.isEmpty) return;

    _marksOnScreen = _transition.at(_curve.transform(_animation.value));

    canvas.save();
    canvas.clipRect(plotArea);
    for (final mark in _marksOnScreen) {
      switch (mark) {
        case PathMark():
          _paintPath(canvas, mark, plotArea);
        case PointsMark():
          _paintPoints(canvas, mark, plotArea);
      }
    }
    canvas.restore();

    for (final axis in _axes) {
      axis.paint(canvas, _coord, plotArea);
    }
  }

  void _paintPath(Canvas canvas, PathMark mark, Rect plotArea) {
    final points = mark.points;
    // A line needs at least two points.
    if (points.length < 4) return;

    final start = _coord.project(points[0], points[1], plotArea);
    final path = Path()..moveTo(start.dx, start.dy);
    for (var i = 2; i < points.length; i += 2) {
      final point = _coord.project(points[i], points[i + 1], plotArea);
      path.lineTo(point.dx, point.dy);
    }

    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = mark.color
        ..strokeWidth = mark.strokeWidth
        ..strokeJoin = StrokeJoin.round,
    );
  }

  void _paintPoints(Canvas canvas, PointsMark mark, Rect plotArea) {
    final positions = mark.positions;
    final screenPositions = Float32List(positions.length);
    for (var i = 0; i < positions.length; i += 2) {
      final point = _coord.project(positions[i], positions[i + 1], plotArea);
      screenPositions[i] = point.dx;
      screenPositions[i + 1] = point.dy;
    }

    // All the points in a single draw call: a round cap of width 2 × radius
    // draws each point as a disc.
    canvas.drawRawPoints(
      PointMode.points,
      screenPositions,
      Paint()
        ..color = mark.color
        ..strokeWidth = mark.radius * 2
        ..strokeCap = StrokeCap.round,
    );
  }
}
