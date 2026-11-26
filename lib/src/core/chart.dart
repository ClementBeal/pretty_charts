import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'blended_coord.dart';
import 'chart_controller.dart';
import 'core.dart';
import 'marks_transition.dart';

/// How the chart animates when its layers or its coord change.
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
/// following [transition]. When the coord changes (new axis ranges), the axes
/// and the marks move together the same way.
///
/// With [interactive], the user can drag to pan, pinch or scroll to zoom, and
/// double-tap to go back to [coord]. The [controller] holds that view.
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
    this.controller,
    this.interactive = false,
  });

  final Coord coord;

  /// Drawn around the plot area. Without axes, the plot fills the whole chart.
  final List<ChartAxis> axes;

  /// Drawn in order: the last one is on top.
  final List<ChartLayer> layers;

  final ChartTransition transition;

  /// Holds the zoom and pan. The chart creates its own when null.
  final ChartController? controller;

  /// Whether the user can zoom and pan. Off by default, so that a chart in a
  /// scrolling list does not catch the scroll.
  final bool interactive;

  @override
  State<Chart> createState() => _ChartState();
}

/// Owns the animation clock, which a render object cannot create, and turns
/// gestures into views for the controller. The animation itself is driven by
/// [RenderChart], without rebuilding widgets.
class _ChartState extends State<Chart> with SingleTickerProviderStateMixin {
  late final _animation = AnimationController(
    vsync: this,
    duration: widget.transition.duration,
    // Nothing to animate on the first frame.
    value: 1,
  );

  final _renderKey = GlobalKey();

  ChartController? _ownController;
  ChartController get _controller =>
      widget.controller ?? (_ownController ??= ChartController());

  /// Whether the next coord change is animated: yes for a new coord or a
  /// reset, no for a gesture, which must follow the fingers.
  var _animateCoordChange = true;

  /// Scale gestures report the zoom since they started; this is the one of
  /// the previous update, to zoom by the difference only.
  var _previousGestureScale = 1.0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onViewChanged);
  }

  @override
  void didUpdateWidget(Chart oldWidget) {
    super.didUpdateWidget(oldWidget);
    _animation.duration = widget.transition.duration;
    _animateCoordChange = true;

    if (widget.controller != oldWidget.controller) {
      (oldWidget.controller ?? _ownController)?.removeListener(_onViewChanged);
      if (widget.controller != null) {
        _ownController?.dispose();
        _ownController = null;
      }
      _controller.addListener(_onViewChanged);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onViewChanged);
    _ownController?.dispose();
    _animation.dispose();
    super.dispose();
  }

  void _onViewChanged() =>
      setState(() => _animateCoordChange = _controller.animatesToView);

  RenderChart? get _renderChart =>
      _renderKey.currentContext?.findRenderObject() as RenderChart?;

  /// Applies a gesture to what is on screen, even in the middle of a
  /// transition.
  void _zoomAndPan({
    required Offset focalPoint,
    double factor = 1,
    Offset delta = Offset.zero,
  }) {
    final chart = _renderChart;
    if (chart == null || chart.plotArea.isEmpty) return;
    final plotArea = chart.plotArea;
    _controller.jumpTo(
      chart.coordOnScreen
          .panned(delta, plotArea)
          .zoomed(focalPoint, factor, plotArea),
    );
  }

  void _onScaleStart(ScaleStartDetails details) => _previousGestureScale = 1;

  void _onScaleUpdate(ScaleUpdateDetails details) {
    _zoomAndPan(
      focalPoint: details.localFocalPoint,
      factor: details.scale / _previousGestureScale,
      delta: details.focalPointDelta,
    );
    _previousGestureScale = details.scale;
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    // Claim the scroll, so that a scrolling parent does not scroll as well.
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      // Scrolling up zooms in; 200 pixels of scroll zoom by a factor of e.
      _zoomAndPan(
        focalPoint: event.localPosition,
        factor: math.exp(-event.scrollDelta.dy / 200),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final chart = _ChartRenderObjectWidget(
      key: _renderKey,
      coord: _controller.view ?? widget.coord,
      animateCoordChange: _animateCoordChange,
      axes: widget.axes,
      layers: widget.layers,
      animation: _animation,
      curve: widget.transition.curve,
    );
    if (!widget.interactive) return chart;

    return Listener(
      onPointerSignal: _onPointerSignal,
      child: GestureDetector(
        onScaleStart: _onScaleStart,
        onScaleUpdate: _onScaleUpdate,
        onDoubleTap: _controller.reset,
        child: chart,
      ),
    );
  }
}

class _ChartRenderObjectWidget extends LeafRenderObjectWidget {
  const _ChartRenderObjectWidget({
    super.key,
    required this.coord,
    required this.animateCoordChange,
    required this.axes,
    required this.layers,
    required this.animation,
    required this.curve,
  });

  final Coord coord;
  final bool animateCoordChange;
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
      ..setCoord(coord, animate: animateCoordChange)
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
/// When the layers or the coord change, a transition goes from what is on
/// screen to the new marks and the new coord, and each tick of the animation
/// repaints the interpolated state. A transition that interrupts another one
/// starts from what is on screen, so nothing jumps.
class RenderChart extends RenderBox {
  RenderChart({
    required Coord coord,
    required List<ChartAxis> axes,
    required List<ChartLayer> layers,
    required AnimationController animation,
    required Curve curve,
  })  : _coordAsGiven = coord,
        _axes = axes,
        _layers = layers,
        _animation = animation,
        _curve = curve {
    _targetMarks = _buildMarks(layers);
    _marksTransition = MarksTransition.none(_targetMarks);
    _marksOnScreen = _targetMarks;
    _coord = _fitToMarks(coord, _targetMarks);
    _marginsTo = _measureAxes(_coord);
    _marginsFrom = _marginsTo;
  }

  /// The coord given by the widget, possibly with automatic scales.
  Coord _coordAsGiven;

  /// The coord to reach: [_coordAsGiven] fitted to the marks to reach.
  late Coord _coord;

  /// The coord the current transition started from, or null when the coord
  /// is not animated.
  Coord? _coordFrom;

  /// Moves to [value], animated or immediately.
  void setCoord(Coord value, {required bool animate}) {
    if (value == _coordAsGiven) return;
    _coordAsGiven = value;
    final fitted = _fitToMarks(value, _targetMarks);
    if (animate) {
      _startTransition(coord: fitted);
    } else {
      _coord = fitted;
      _coordFrom = null;
      _marginsTo = _measureAxes(fitted);
    }
    markNeedsLayout();
  }

  /// The coord at the current point of the transition.
  Coord get coordOnScreen {
    final from = _coordFrom;
    final progress = _progress;
    if (from == null || progress >= 1) return _coord;
    return from.lerpTo(_coord, progress) ??
        BlendedCoord(from, _coord, progress);
  }

  /// Fits the automatic scales of [coord] to the data of [marks].
  static Coord _fitToMarks(Coord coord, List<Mark> marks) {
    var (firstMin, firstMax) = (double.infinity, double.negativeInfinity);
    var (secondMin, secondMax) = (double.infinity, double.negativeInfinity);
    for (final mark in marks) {
      final coordinates = switch (mark) {
        PathMark() => mark.points,
        PointsMark() => mark.positions,
        RectsMark() => mark.corners,
      };
      for (var i = 0; i < coordinates.length; i += 2) {
        final (first, second) = (coordinates[i], coordinates[i + 1]);
        if (!first.isFinite || !second.isFinite) continue;
        firstMin = math.min(firstMin, first);
        firstMax = math.max(firstMax, first);
        secondMin = math.min(secondMin, second);
        secondMax = math.max(secondMax, second);
      }
    }
    // No finite data point: the ranges stay empty.
    final hasData = firstMin <= firstMax;
    return coord.fitToData(
      hasData ? (min: firstMin, max: firstMax) : null,
      hasData ? (min: secondMin, max: secondMax) : null,
    );
  }

  List<ChartAxis> _axes;
  set axes(List<ChartAxis> value) {
    if (listEquals(value, _axes)) return;
    _axes = value;
    _marginsTo = _measureAxes(_coord);
    _marginsFrom = _marginsTo;
    markNeedsLayout();
  }

  /// Room the axes need around the plot area in [coord].
  EdgeInsets _measureAxes(Coord coord) {
    var margins = EdgeInsets.zero;
    for (final axis in _axes) {
      final needed = axis.measure(coord);
      // Axes share the corners: the bottom axis and the left axis both need
      // room in the bottom left corner, but the same room.
      margins = EdgeInsets.fromLTRB(
        math.max(margins.left, needed.left),
        math.max(margins.top, needed.top),
        math.max(margins.right, needed.right),
        math.max(margins.bottom, needed.bottom),
      );
    }
    return margins;
  }

  /// The margins when the current transition started, and the ones the coord
  /// to reach needs. They are interpolated with the coord, so that the plot
  /// area changes smoothly instead of following each tick label.
  late EdgeInsets _marginsFrom;
  late EdgeInsets _marginsTo;

  EdgeInsets get _marginsOnScreen => _coordFrom == null
      ? _marginsTo
      : EdgeInsets.lerp(_marginsFrom, _marginsTo, _progress)!;

  final AnimationController _animation;

  Curve _curve;
  set curve(Curve value) {
    if (value == _curve) return;
    _curve = value;
    markNeedsPaint();
  }

  double get _progress => _curve.transform(_animation.value);

  List<ChartLayer> _layers;

  /// The marks to reach.
  late List<Mark> _targetMarks;
  late MarksTransition _marksTransition;

  /// The marks of the last paint.
  late List<Mark> _marksOnScreen;

  set layers(List<ChartLayer> value) {
    if (listEquals(value, _layers)) return;
    _layers = value;
    final marks = _buildMarks(value);
    // New data may change the automatic scales.
    _startTransition(coord: _fitToMarks(_coordAsGiven, marks), marks: marks);
    markNeedsLayout();
  }

  /// Animates from what is on screen to [coord] and [marks]; the one that is
  /// not given keeps its current target.
  void _startTransition({Coord? coord, List<Mark>? marks}) {
    final coordOnScreen = this.coordOnScreen;
    _marginsFrom = _marginsOnScreen;
    if (coord != null && coord != _coord) {
      _coord = coord;
      _marginsTo = _measureAxes(coord);
    }
    _coordFrom = coordOnScreen == _coord ? null : coordOnScreen;

    if (marks != null) _targetMarks = marks;
    _marksTransition = identical(_marksOnScreen, _targetMarks)
        ? MarksTransition.none(_targetMarks)
        : MarksTransition(_marksOnScreen, _targetMarks);

    _animation.forward(from: 0);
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

  /// The whole chart receives pointer events, for zoom and pan.
  @override
  bool hitTestSelf(Offset position) => true;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _animation.addListener(_onAnimationTick);
  }

  @override
  void detach() {
    _animation.removeListener(_onAnimationTick);
    super.detach();
  }

  void _onAnimationTick() {
    // While the coord moves, so may the margins.
    if (_coordFrom != null) {
      markNeedsLayout();
    } else {
      markNeedsPaint();
    }
  }

  /// Where the layers are drawn, relative to the chart's top left corner.
  Rect get plotArea => _plotArea;
  Rect _plotArea = Rect.zero;

  @override
  void performLayout() {
    _plotArea = _marginsOnScreen.deflateRect(Offset.zero & size);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final plotArea = _plotArea.shift(offset);
    // The chart is too small to leave any room for the plot.
    if (plotArea.isEmpty) return;

    final coord = coordOnScreen;
    _marksOnScreen = _marksTransition.at(_progress);

    // Under the marks: a grid must not hide the data.
    for (final axis in _axes) {
      axis.paint(canvas, coord, plotArea);
    }

    canvas.save();
    canvas.clipRect(plotArea);
    for (final mark in _marksOnScreen) {
      switch (mark) {
        case PathMark():
          _paintPath(canvas, mark, coord, plotArea);
        case PointsMark():
          _paintPoints(canvas, mark, coord, plotArea);
        case RectsMark():
          _paintRects(canvas, mark, coord, plotArea);
      }
    }
    canvas.restore();
  }

  /// Enough for a segment going all around a polar chart to look round.
  static const _piecesPerCurvedSegment = 32;

  static void _paintPath(
    Canvas canvas,
    PathMark mark,
    Coord coord,
    Rect plotArea,
  ) {
    final points = mark.points;
    // A line needs at least two points.
    if (points.length < 4) return;

    final start = coord.project(points[0], points[1], plotArea);
    final path = Path()..moveTo(start.dx, start.dy);
    for (var i = 2; i < points.length; i += 2) {
      _lineTo(
        path,
        coord,
        plotArea,
        from: (points[i - 2], points[i - 1]),
        to: (points[i], points[i + 1]),
      );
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

  /// Adds the segment between two data points to [path], which ends at
  /// [from]. In a coord that bends straight lines, the segment is drawn as
  /// small pieces, so that it follows the coord.
  static void _lineTo(
    Path path,
    Coord coord,
    Rect plotArea, {
    required (double, double) from,
    required (double, double) to,
  }) {
    final (fromX, fromY) = from;
    final (toX, toY) = to;
    final pieces = coord.preservesStraightLines ? 1 : _piecesPerCurvedSegment;
    for (var piece = 1; piece <= pieces; piece++) {
      final fraction = piece / pieces;
      final point = coord.project(
        fromX + (toX - fromX) * fraction,
        fromY + (toY - fromY) * fraction,
        plotArea,
      );
      path.lineTo(point.dx, point.dy);
    }
  }

  /// All the rectangles of [mark] as one path, in a single draw call.
  static void _paintRects(
    Canvas canvas,
    RectsMark mark,
    Coord coord,
    Rect plotArea,
  ) {
    final corners = mark.corners;
    final path = Path();
    for (var i = 0; i < corners.length; i += 4) {
      final (left, bottom, right, top) =
          (corners[i], corners[i + 1], corners[i + 2], corners[i + 3]);
      final start = coord.project(left, bottom, plotArea);
      path.moveTo(start.dx, start.dy);
      // Around the rectangle, edge by edge: each one may bend.
      _lineTo(path, coord, plotArea, from: (left, bottom), to: (right, bottom));
      _lineTo(path, coord, plotArea, from: (right, bottom), to: (right, top));
      _lineTo(path, coord, plotArea, from: (right, top), to: (left, top));
      _lineTo(path, coord, plotArea, from: (left, top), to: (left, bottom));
      path.close();
    }
    canvas.drawPath(path, Paint()..color = mark.color);
  }

  static void _paintPoints(
    Canvas canvas,
    PointsMark mark,
    Coord coord,
    Rect plotArea,
  ) {
    final positions = mark.positions;
    final screenPositions = Float32List(positions.length);
    for (var i = 0; i < positions.length; i += 2) {
      final point = coord.project(positions[i], positions[i + 1], plotArea);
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
