import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'blended_coord.dart';
import 'cartesian.dart';
import 'cartesian_3d.dart';
import 'chart_controller.dart';
import 'core.dart';
import 'mark_painting.dart';
import 'mark_painting_3d.dart';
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
/// With [tooltipBuilder], the data item under the pointer is highlighted and
/// described in a tooltip: on hover with a mouse, on tap with a finger.
/// [onSelected] tells which item the user taps.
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
    this.tooltipBuilder,
    this.onSelected,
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

  /// The content of the tooltip for [ChartHit]: usually a [Text] of its
  /// values. The chart puts it in a bubble next to the item. No tooltip when
  /// null.
  final Widget Function(BuildContext context, ChartHit hit)? tooltipBuilder;

  /// Called with the data item the user taps, or with null when they tap
  /// away from the data.
  final ValueChanged<ChartHit?>? onSelected;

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

  /// The data item under the pointer, highlighted, and where it is in the
  /// chart's pixels.
  ({ChartHit hit, Offset pixel})? _pointed;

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
    // The data may have changed: the item may not be there anymore.
    _pointed = null;

    if (widget.controller != oldWidget.controller) {
      (oldWidget.controller ?? _ownController)?.removeListener(_onViewChanged);
      if (widget.controller != null) {
        _ownController?.dispose();
        _ownController = null;
      }
      _controller.addListener(_onViewChanged);
    }
    if (widget.coord != oldWidget.coord) _carryViewOver(oldWidget);
  }

  /// The app changed the coord while the user was zoomed or panned: the view
  /// moves to the new coord instead of hiding it, showing the same part of
  /// the plot. Switching the y axis to a log scale after panning along x
  /// keeps the same stretch of x, and morphs y.
  void _carryViewOver(Chart oldWidget) {
    final view = _controller.view;
    final chart = _renderChart;
    if (view == null || chart == null) return;
    // The view was made from the old coord, fitted to the data on screen.
    final oldBase = chart.fitToData(oldWidget.coord);
    final newBase = RenderChart._fitToMarks(
      widget.coord,
      RenderChart._buildMarks(widget.layers),
    );
    _controller.animateTo(_carriedOver(view, oldBase, newBase));
  }

  @override
  void dispose() {
    _controller.removeListener(_onViewChanged);
    _ownController?.dispose();
    _animation.dispose();
    super.dispose();
  }

  void _onViewChanged() => setState(() {
        _animateCoordChange = _controller.animatesToView;
        // The item has moved away from the pointer.
        _pointed = null;
      });

  /// Points at the data item at [position], a pixel of the chart.
  void _pointAt(Offset position) {
    final chart = _renderChart;
    final hit = chart?.hitAt(position);
    if (hit == _pointed?.hit) return;
    setState(() {
      _pointed = hit == null ? null : (hit: hit, pixel: chart!.pixelOf(hit));
    });
  }

  /// Where the only finger on the chart went down, or null when there is
  /// none or several: a pinch is not a tap.
  ({int pointer, Offset position})? _down;

  void _onPointerDown(PointerDownEvent event) {
    _down = _down == null && event.buttons == kPrimaryButton
        ? (pointer: event.pointer, position: event.localPosition)
        : null;
  }

  /// A tap, as soon as the finger is up. Not a [GestureDetector]'s tap,
  /// which waits until it cannot be a double-tap: a double-tap is two taps
  /// here, and also goes back to the chart coord.
  void _onPointerUp(PointerUpEvent event) {
    final down = _down;
    _down = null;
    if (down == null || down.pointer != event.pointer) return;
    // A drag that pans the chart.
    if ((event.localPosition - down.position).distance > kTouchSlop) return;
    _pointAt(event.localPosition);
    widget.onSelected?.call(_pointed?.hit);
  }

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
          .panned(focalPoint - delta, focalPoint, plotArea)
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
    final pointed = _pointed;
    final tooltipBuilder = widget.tooltipBuilder;
    Widget chart = _ChartRenderObjectWidget(
      key: _renderKey,
      coord: _controller.view ?? widget.coord,
      animateCoordChange: _animateCoordChange,
      axes: widget.axes,
      layers: widget.layers,
      animation: _animation,
      curve: widget.transition.curve,
      highlight: pointed?.hit,
    );

    final pointsAtData = tooltipBuilder != null || widget.onSelected != null;
    if (tooltipBuilder != null) {
      chart = Stack(
        children: [
          chart,
          if (pointed != null)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomSingleChildLayout(
                  delegate: _TooltipLayout(pointed.pixel),
                  child: _TooltipBubble(
                    child: tooltipBuilder(context, pointed.hit),
                  ),
                ),
              ),
            ),
        ],
      );
    }
    if (widget.interactive) {
      chart = GestureDetector(
        onScaleStart: _onScaleStart,
        onScaleUpdate: _onScaleUpdate,
        onDoubleTap: _controller.reset,
        child: chart,
      );
    }
    if (pointsAtData) {
      chart = MouseRegion(
        onHover: (event) => _pointAt(event.localPosition),
        onExit: (_) => setState(() => _pointed = null),
        child: chart,
      );
    }
    if (widget.interactive || pointsAtData) {
      chart = Listener(
        onPointerSignal: widget.interactive ? _onPointerSignal : null,
        onPointerDown: pointsAtData ? _onPointerDown : null,
        onPointerUp: pointsAtData ? _onPointerUp : null,
        onPointerCancel: pointsAtData ? (_) => _down = null : null,
        // The chart is hit even where it paints nothing.
        behavior: HitTestBehavior.opaque,
        child: chart,
      );
    }
    return chart;
  }
}

/// Puts the tooltip above and right of the item, or on the other side when
/// it would go out of the chart.
class _TooltipLayout extends SingleChildLayoutDelegate {
  _TooltipLayout(this.itemPixel);

  final Offset itemPixel;

  /// Between the item and the tooltip, enough not to hide the highlight.
  static const _gap = 12.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      constraints.loosen();

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    var left = itemPixel.dx + _gap;
    if (left + childSize.width > size.width) {
      left = itemPixel.dx - _gap - childSize.width;
    }
    var top = itemPixel.dy - _gap - childSize.height;
    if (top < 0) top = itemPixel.dy + _gap;
    return Offset(
      left.clamp(0, math.max(0, size.width - childSize.width)),
      top.clamp(0, math.max(0, size.height - childSize.height)),
    );
  }

  @override
  bool shouldRelayout(_TooltipLayout oldDelegate) =>
      oldDelegate.itemPixel != itemPixel;
}

class _TooltipBubble extends StatelessWidget {
  const _TooltipBubble({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xE6212121),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: Color(0xFFFFFFFF), fontSize: 12),
            child: child,
          ),
        ),
      );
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
    required this.highlight,
  });

  final Coord coord;
  final bool animateCoordChange;
  final List<ChartAxis> axes;
  final List<ChartLayer> layers;
  final AnimationController animation;
  final Curve curve;
  final ChartHit? highlight;

  @override
  RenderChart createRenderObject(BuildContext context) => RenderChart(
        coord: coord,
        axes: axes,
        layers: layers,
        animation: animation,
        curve: curve,
      )..highlight = highlight;

  @override
  void updateRenderObject(BuildContext context, RenderChart renderObject) {
    renderObject
      ..setCoord(coord, animate: animateCoordChange)
      ..axes = axes
      ..curve = curve
      ..layers = layers
      ..highlight = highlight;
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

  ChartHit? _highlight;

  /// The data item to show above the others, or null.
  set highlight(ChartHit? value) {
    if (value == _highlight) return;
    _highlight = value;
    markNeedsPaint();
  }

  /// About a fingertip: how far from a point the pointer can be to reach it.
  static const _hitRadius = 24.0;

  /// The data item at [position], a pixel of the chart, or null.
  ChartHit? hitAt(Offset position) {
    // Zoomed in, a 3D box shows marks beyond the plot area: see paint.
    final area = coordOnScreen is Coord3D ? Offset.zero & size : _plotArea;
    if (!area.contains(position)) return null;
    // The marks left out of the clip cannot be pointed at.
    if (coordOnScreen.clip(_plotArea) case final clip?
        when !clip.contains(position)) {
      return null;
    }
    // The marks with three values are drawn over the others.
    final hit = hitTest3DMarks(
          _targetMarks.whereType<Mark3D>().toList(),
          position,
          coordOnScreen,
          _plotArea,
          maxDistance: _hitRadius,
        ) ??
        hitTestMarks(
          _targetMarks,
          position,
          coordOnScreen,
          _plotArea,
          maxDistance: _hitRadius,
        );
    if (hit == null) return null;
    return ChartHit(
      mark: hit.mark,
      index: hit.index,
      x: hit.x,
      y: hit.y,
      z: hit.z,
      item: _layers
          .map((layer) => layer.itemOfMark(hit.mark.key, hit.index))
          .nonNulls
          .firstOrNull,
    );
  }

  /// Where [hit] is, in the chart's pixels.
  Offset pixelOf(ChartHit hit) => switch (hit.z) {
        final z? =>
          project3DPoint(coordOnScreen, hit.x, hit.y, z, _plotArea).pixel,
        null => coordOnScreen.project(hit.x, hit.y, _plotArea),
      };

  /// The coord at the current point of the transition.
  Coord get coordOnScreen {
    final from = _coordFrom;
    final progress = _progress;
    if (from == null || progress >= 1) return _coord;
    // Exactly where the transition starts: a transition starting from there
    // starts from that coord, not from a blend of it.
    if (progress <= 0) return from;
    return from.lerpTo(_coord, progress) ??
        BlendedCoord(from, _coord, progress);
  }

  /// [coord] with its automatic scales fitted to the data on screen.
  Coord fitToData(Coord coord) => _fitToMarks(coord, _targetMarks);

  /// Fits the automatic scales of [coord] to the data of [marks].
  static Coord _fitToMarks(Coord coord, List<Mark> marks) {
    var (firstMin, firstMax) = (double.infinity, double.negativeInfinity);
    var (secondMin, secondMax) = (double.infinity, double.negativeInfinity);
    var (thirdMin, thirdMax) = (double.infinity, double.negativeInfinity);
    void addPoint(double first, double second) {
      if (!first.isFinite || !second.isFinite) return;
      firstMin = math.min(firstMin, first);
      firstMax = math.max(firstMax, first);
      secondMin = math.min(secondMin, second);
      secondMax = math.max(secondMax, second);
    }

    void addThird(double third) {
      if (!third.isFinite) return;
      thirdMin = math.min(thirdMin, third);
      thirdMax = math.max(thirdMax, third);
    }

    for (final mark in marks) {
      switch (mark) {
        case Points3DMark(positions: final coordinates) ||
              Path3DMark(points: final coordinates):
          for (var i = 0; i < coordinates.length; i += 3) {
            addPoint(coordinates[i], coordinates[i + 1]);
            addThird(coordinates[i + 2]);
          }
        // The corners of its grid, and its heights.
        case SurfaceMark(:final x, :final y, :final values):
          addPoint(x.min, y.min);
          addPoint(x.max, y.max);
          values.forEach(addThird);
        default:
      }
      final coordinates = switch (mark) {
        PathMark() => mark.points,
        PointsMark() => mark.positions,
        RectsMark() => mark.corners,
        ShapesMark(:final shapes) => Float64List.fromList([
            for (final shape in shapes) ...shape,
          ]),
        // Texts describe the data, they are not data.
        TextMark() => Float64List(0),
        // The corners of its grid.
        ContourMark(:final x, :final y) =>
          Float64List.fromList([x.min, y.min, x.max, y.max]),
        // Added above, with their third values.
        Mark3D() => Float64List(0),
      };
      for (var i = 0; i < coordinates.length; i += 2) {
        addPoint(coordinates[i], coordinates[i + 1]);
      }
    }
    // No finite data point: the ranges stay empty.
    final hasData = firstMin <= firstMax;
    return coord.fitToData(
      hasData ? (min: firstMin, max: firstMax) : null,
      hasData ? (min: secondMin, max: secondMax) : null,
      thirdMin <= thirdMax ? (min: thirdMin, max: thirdMax) : null,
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
    // The marks on screen come from the old layers, the new ones from these.
    _seriesOf = {..._seriesOfLayers(_layers), ..._seriesOfLayers(value)};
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
        : MarksTransition(_marksOnScreen, _targetMarks, seriesOf: _seriesOf);

    _animation.forward(from: 0);
  }

  /// The series of the marks of the layers, by key: their labels. Marks of
  /// the same series turn into each other, whatever their keys.
  Map<Object, Object?> _seriesOf = const {};

  static Map<Object, Object?> _seriesOfLayers(List<ChartLayer> layers) => {
        for (final layer in layers) layer.key: layer.legendEntry?.label,
      };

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

    // Zoomed in, a 3D box reaches beyond the plot area, into the room of
    // the axes and out of the chart: its walls and the marks in it go as
    // far as the edges of the chart, and stop there together.
    final is3D = coord is Coord3D;
    final markArea = is3D ? offset & size : plotArea;
    if (is3D) {
      canvas
        ..save()
        ..clipRect(markArea);
    }

    // Under the marks: a grid must not hide the data.
    for (final axis in _axes) {
      axis.paint(canvas, coord, plotArea);
    }

    canvas.save();
    canvas.clipRect(markArea);
    if (coord.clip(plotArea) case final clip?) canvas.clipPath(clip);
    for (final mark in _marksOnScreen) {
      if (mark is! Mark3D) paintMark(canvas, mark, coord, plotArea);
    }
    // Over the others, all together, so that the nearest hide the
    // farthest: those on the floor of a 3D box are under them all.
    paint3DMarks(
      canvas,
      _marksOnScreen.whereType<Mark3D>().toList(),
      coord,
      plotArea,
    );
    if (_highlight case final hit?) {
      paintHighlight(canvas, hit, coord, plotArea);
    }
    canvas.restore();

    for (final axis in _axes) {
      axis.paintOver(canvas, coord, plotArea);
    }
    if (is3D) canvas.restore();
  }
}

/// [view], the user's zoom and pan of [base], moved to [newBase]: the same
/// part of the plot, each scale of [newBase] zoomed and panned like that of
/// [base] was. Null when the user's view cannot be kept, as when a Cartesian
/// becomes a Polar: the chart then shows [newBase].
Coord? _carriedOver(Coord view, Coord base, Coord newBase) => switch ((
      view,
      base,
      newBase,
    )) {
      (final Cartesian view, final Cartesian base, final Cartesian newBase) =>
        Cartesian(
          x: _carriedOverScale(view.x, base.x, newBase.x),
          y: _carriedOverScale(view.y, base.y, newBase.y),
        ),
      // Zooming and dragging only move the camera around the box. When the
      // app moves it, it shows the box from there.
      (
        final Cartesian3D view,
        final Cartesian3D base,
        final Cartesian3D newBase
      )
          when newBase.camera == base.camera =>
        newBase.withCamera(view.camera),
      _ => null,
    };

Scale _carriedOverScale(Scale view, Scale base, Scale newBase) {
  // The part of [base] the user is looking at, as positions in it: 0.2 to
  // 0.6 after zooming on a part of it, 0.5 to 1.5 after panning by half.
  final start = base.normalize(view.denormalize(0));
  final end = base.normalize(view.denormalize(1));
  if (!start.isFinite || !end.isFinite || start == end) return newBase;
  // An axis the user did not touch.
  if (start.abs() < _sameView && (end - 1).abs() < _sameView) {
    return newBase;
  }
  // Panned so that position [start] is at 0, then zoomed around it.
  return newBase.panned(-start).zoomed(0, 1 / (end - start));
}

/// Far below a pixel, far above the rounding errors of a double.
const _sameView = 1e-9;
