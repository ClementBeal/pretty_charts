import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'axis_labels.dart' show ChartTheme;
import 'blended_coord.dart';
import 'cartesian.dart';
import 'cartesian_3d.dart';
import 'chart_controller.dart';
import 'core.dart';
import 'mark_equality.dart';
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
    this.zoomable = true,
    this.tooltipBuilder,
    this.onHovered,
    this.onSelected,
    this.theme = ChartTheme.light,
    this.crosshairColor,
    this.plotAspectRatio,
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

  /// Whether an [interactive] chart zooms when the user pinches or scrolls.
  /// When false, dragging is its only gesture: scrolling over it, with the
  /// wheel or the trackpad, scrolls the page it is in.
  final bool zoomable;

  /// The content of the tooltip for [ChartHit]: usually a [Text] of its
  /// values. The chart puts it in a bubble next to the item. No tooltip when
  /// null.
  final Widget Function(BuildContext context, ChartHit hit)? tooltipBuilder;

  /// Called with the data item the mouse comes over, or with null when it
  /// leaves the data.
  final ValueChanged<ChartHit?>? onHovered;

  /// Called with the data item the user taps, or with null when they tap
  /// away from the data.
  final ValueChanged<ChartHit?>? onSelected;

  /// The colors of the axes, the grid and the tooltip.
  final ChartTheme theme;

  /// When not null, two lines of this color cross at the pointer, across
  /// the plot area, to read values on the axes.
  final Color? crosshairColor;

  /// The width of the plot area over its height, whatever the room the axes
  /// take: with 1 and the same range on both axes, a circle stays round. The
  /// plot is then centered in the space left. When null, it fills that space.
  final double? plotAspectRatio;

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
    // Rebuilt by a listener of the controller in the middle of a gesture, the
    // chart still follows the fingers.
    if (widget.coord != oldWidget.coord ||
        widget.controller != oldWidget.controller) {
      _animateCoordChange = true;
    }
    if (_pointed case final pointed?) {
      final hit = widget.coord == oldWidget.coord
          ? _renderChart?.hitAfter(widget.layers, pointed.hit)
          : null;
      _pointed = hit == null ? null : (hit: hit, pixel: pointed.pixel);
    }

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

  /// Where the mouse is over the chart, for the crosshair.
  Offset? _hover;

  /// Points at the data item at [position], a pixel of the chart.
  void _pointAt(Offset position) {
    final chart = _renderChart;
    final hit = chart?.hitAt(position);
    if (hit == _pointed?.hit) return;
    setState(() {
      _pointed = hit == null ? null : (hit: hit, pixel: chart!.pixelOf(hit));
    });
  }

  void _hoverAt(Offset position) {
    final before = _pointed?.hit;
    _pointAt(position);
    if (_pointed?.hit != before) widget.onHovered?.call(_pointed?.hit);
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

  void _onPanUpdate(DragUpdateDetails details) => _zoomAndPan(
        focalPoint: details.localPosition,
        delta: details.delta,
      );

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
      theme: widget.theme,
      plotAspectRatio: widget.plotAspectRatio,
    );

    final pointsAtData = tooltipBuilder != null ||
        widget.onHovered != null ||
        widget.onSelected != null;
    if (pointsAtData) {
      chart = Stack(
        children: [
          chart,
          // On its own, so that pointing at the data does not paint all of it
          // again.
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _HighlightPainter(
                  pointed == null ? null : _renderChart,
                  pointed?.hit,
                  _animation,
                ),
              ),
            ),
          ),
          if (tooltipBuilder != null && pointed != null)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomSingleChildLayout(
                  delegate: _TooltipLayout(pointed.pixel),
                  child: _TooltipBubble(
                    theme: widget.theme,
                    child: tooltipBuilder(context, pointed.hit),
                  ),
                ),
              ),
            ),
        ],
      );
    }
    final crosshairColor = widget.crosshairColor;
    if (crosshairColor != null) {
      chart = Stack(
        children: [
          chart,
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _CrosshairPainter(
                  _renderChart?.plotArea ?? Rect.zero,
                  _hover,
                  crosshairColor,
                ),
              ),
            ),
          ),
        ],
      );
    }
    if (widget.interactive) {
      chart = GestureDetector(
        onScaleStart: widget.zoomable ? _onScaleStart : null,
        onScaleUpdate: widget.zoomable ? _onScaleUpdate : null,
        onPanUpdate: widget.zoomable ? null : _onPanUpdate,
        onDoubleTap: _controller.reset,
        // The scale gesture takes the trackpad whatever this says.
        supportedDevices: {...PointerDeviceKind.values}
          ..remove(PointerDeviceKind.trackpad),
        child: chart,
      );
    }
    if (pointsAtData || crosshairColor != null) {
      chart = MouseRegion(
        onHover: (event) {
          if (pointsAtData) _hoverAt(event.localPosition);
          if (crosshairColor != null) {
            setState(() => _hover = event.localPosition);
          }
        },
        onExit: (_) {
          if (_pointed != null) widget.onHovered?.call(null);
          setState(() {
            _pointed = null;
            _hover = null;
          });
        },
        child: chart,
      );
    }
    if (widget.interactive || pointsAtData) {
      chart = Listener(
        onPointerSignal:
            widget.interactive && widget.zoomable ? _onPointerSignal : null,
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

/// The outline around the data item under the pointer, over [chart].
class _HighlightPainter extends CustomPainter {
  _HighlightPainter(this.chart, this.hit, Listenable animation)
      : super(repaint: animation);

  final RenderChart? chart;
  final ChartHit? hit;

  @override
  void paint(Canvas canvas, Size size) {
    if (hit case final hit?) chart?.paintHighlightOf(hit, canvas);
  }

  /// The chart may have moved the item: it zooms without another [hit].
  @override
  bool shouldRepaint(_HighlightPainter old) => hit != null || old.hit != null;
}

/// The two lines of the crosshair, across the plot area, through [position].
class _CrosshairPainter extends CustomPainter {
  const _CrosshairPainter(this.plotArea, this.position, this.color);

  final Rect plotArea;
  final Offset? position;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final at = position;
    if (at == null || !plotArea.contains(at)) return;
    final paint = Paint()..color = color;
    canvas
      ..drawLine(
          Offset(at.dx, plotArea.top), Offset(at.dx, plotArea.bottom), paint)
      ..drawLine(
          Offset(plotArea.left, at.dy), Offset(plotArea.right, at.dy), paint);
  }

  @override
  bool shouldRepaint(_CrosshairPainter old) =>
      old.plotArea != plotArea ||
      old.position != position ||
      old.color != color;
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
  const _TooltipBubble({required this.theme, required this.child});

  final ChartTheme theme;
  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: theme.tooltipBackground,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: DefaultTextStyle.merge(
            style: TextStyle(color: theme.tooltipText, fontSize: 12),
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
    required this.theme,
    required this.plotAspectRatio,
  });

  final double? plotAspectRatio;
  final ChartTheme theme;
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
        theme: theme,
      )..plotAspectRatio = plotAspectRatio;

  @override
  void updateRenderObject(BuildContext context, RenderChart renderObject) {
    renderObject
      ..theme = theme
      ..setCoord(coord, animate: animateCoordChange)
      ..axes = axes
      ..curve = curve
      ..layers = layers
      ..plotAspectRatio = plotAspectRatio;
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
    ChartTheme theme = ChartTheme.light,
  })  : _coordAsGiven = coord,
        _theme = theme,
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

  ChartTheme _theme;
  set theme(ChartTheme value) {
    if (value == _theme) return;
    _theme = value;
    // Another font takes another room.
    _marginsTo = _measureAxes(_coord);
    _marginsFrom = _marginsTo;
    markNeedsLayout();
  }

  /// Shows the data item [hit] above the others, on a canvas over the chart.
  void paintHighlightOf(ChartHit hit, Canvas canvas) {
    if (_plotArea.isEmpty) return;
    final coord = coordOnScreen;
    canvas
      ..save()
      ..clipRect(coord is Coord3D ? Offset.zero & size : _plotArea);
    if (coord.clip(_plotArea) case final clip?) canvas.clipPath(clip);
    paintHighlight(canvas, hit, coord, _plotArea);
    canvas.restore();
  }

  /// [hit] once the chart shows [layers], or null when their data is not the
  /// data on screen: the item may not be there anymore.
  ChartHit? hitAfter(List<ChartLayer> layers, ChartHit hit) {
    if (listEquals(layers, _layers)) return hit;
    if (!sameMarks(_buildMarks(layers), _targetMarks)) return null;
    return ChartHit(
      mark: hit.mark,
      index: hit.index,
      x: hit.x,
      y: hit.y,
      z: hit.z,
      item: _itemIn(layers, hit.mark, hit.index),
    );
  }

  static Object? _itemIn(List<ChartLayer> layers, Mark mark, int index) =>
      layers
          .map((layer) => layer.itemOfMark(mark.key, index))
          .nonNulls
          .firstOrNull;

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
      item: _itemIn(_layers, hit.mark, hit.index),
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
  EdgeInsets _measureAxes(Coord coord) =>
      ChartTheme.paintWith(_theme, () => _measureAxesOf(coord));

  EdgeInsets _measureAxesOf(Coord coord) {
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
    // The page around the chart was built again, from the same data.
    if (sameMarks(marks, _targetMarks)) return;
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

  /// What changes around the chart does not paint it again.
  @override
  bool get isRepaintBoundary => true;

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

  double? _plotAspectRatio;
  set plotAspectRatio(double? value) {
    if (value == _plotAspectRatio) return;
    _plotAspectRatio = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final available = _marginsOnScreen.deflateRect(Offset.zero & size);
    _plotArea = switch (_plotAspectRatio) {
      final ratio? when !available.isEmpty => Alignment.center.inscribe(
          Size(
            math.min(available.width, available.height * ratio),
            math.min(available.height, available.width / ratio),
          ),
          available,
        ),
      _ => available,
    };
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      ChartTheme.paintWith(_theme, () => _paint(context, offset));

  void _paint(PaintingContext context, Offset offset) {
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
