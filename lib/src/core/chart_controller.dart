import 'package:flutter/foundation.dart';

import 'core.dart';

/// What the user zoomed or panned to, shared between the chart and the app.
///
/// Like a `ScrollController`, it is optional: a chart without one creates its
/// own. Give one to read the view, change it from code, or reset it.
///
/// ```dart
/// final controller = ChartController();
/// Chart(controller: controller, interactive: true, ...);
/// controller.reset(); // back to the chart's own coord, animated
/// ```
class ChartController extends ChangeNotifier {
  /// The coord shown instead of the chart's own one, or null when the user has
  /// not zoomed nor panned.
  Coord? get view => _view;
  Coord? _view;

  /// Whether the chart animates to [view] or shows it immediately. Gestures
  /// change the view immediately, to follow the fingers.
  bool get animatesToView => _animatesToView;
  bool _animatesToView = true;

  /// Shows [view] immediately.
  void jumpTo(Coord? view) => _setView(view, animate: false);

  /// Moves to [view] with the chart's transition.
  void animateTo(Coord? view) => _setView(view, animate: true);

  /// Moves back to the chart's own coord with the chart's transition.
  void reset() => animateTo(null);

  void _setView(Coord? view, {required bool animate}) {
    if (view == _view) return;
    _view = view;
    _animatesToView = animate;
    notifyListeners();
  }
}
