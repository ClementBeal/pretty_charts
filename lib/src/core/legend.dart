import 'package:flutter/widgets.dart';

import 'core.dart';

/// The names of [layers] next to their color and symbol: a line, a point or a
/// box. Layers without a label are left out.
///
/// It is a widget of its own, placed anywhere around the chart, with the same
/// layers:
///
/// ```dart
/// final layers = [LineLayer(label: 'Paris', ...), LineLayer(label: 'Rome', ...)];
/// Column(children: [
///   ChartLegend(layers: layers),
///   Expanded(child: Chart(layers: layers, ...)),
/// ])
/// ```
class ChartLegend extends StatelessWidget {
  const ChartLegend({super.key, required this.layers});

  final List<ChartLayer> layers;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 16,
        runSpacing: 4,
        children: [
          for (final layer in layers)
            for (final entry in layer.legendEntries)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CustomPaint(
                    size: _symbolSize,
                    painter: _SymbolPainter(entry.symbol, entry.color),
                  ),
                  const SizedBox(width: 6),
                  Flexible(child: Text(entry.label)),
                ],
              ),
        ],
      );

  static const _symbolSize = Size(16, 12);
}

class _SymbolPainter extends CustomPainter {
  const _SymbolPainter(this.symbol, this.color);

  final LegendSymbol symbol;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final center = size.center(Offset.zero);
    switch (symbol) {
      case LegendSymbol.line:
        canvas.drawLine(
          Offset(0, center.dy),
          Offset(size.width, center.dy),
          paint
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round,
        );
      case LegendSymbol.point:
        canvas.drawCircle(center, size.shortestSide / 3, paint);
      case LegendSymbol.box:
        canvas.drawRect(
          Rect.fromCenter(
            center: center,
            width: size.shortestSide,
            height: size.shortestSide,
          ),
          paint,
        );
    }
  }

  @override
  bool shouldRepaint(_SymbolPainter oldDelegate) =>
      oldDelegate.symbol != symbol || oldDelegate.color != color;
}
