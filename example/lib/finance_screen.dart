import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts.dart';

/// Three months of the made-up prices of a stock, as candles or OHLC bars:
/// - "New prices": the candles move to new ones;
/// - switch between candles and OHLC bars;
/// - hover a candle for its prices;
/// - drag to pan, scroll or pinch to zoom, double-tap to go back.
class FinanceScreen extends StatefulWidget {
  const FinanceScreen({super.key});

  @override
  State<FinanceScreen> createState() => _FinanceScreenState();
}

typedef _Day = ({
  DateTime date,
  double open,
  double high,
  double low,
  double close,
});

class _FinanceScreenState extends State<FinanceScreen> {
  final _random = math.Random(11);
  var _style = CandlestickStyle.candle;
  late var _days = _newDays();

  /// A random walk from 100: each day opens where the day before closed.
  List<_Day> _newDays() {
    final days = <_Day>[];
    var price = 100.0;
    for (var i = 0; i < 90; i++) {
      final open = price;
      final close = open * (1 + (_random.nextDouble() - 0.48) * 0.06);
      days.add((
        date: DateTime(2026, 6, 1 + i),
        open: open,
        high: math.max(open, close) * (1 + _random.nextDouble() * 0.02),
        low: math.min(open, close) * (1 - _random.nextDouble() * 0.02),
        close: close,
      ));
      price = close;
    }
    return days;
  }

  static Widget _tooltip(BuildContext context, ChartHit hit) {
    if (hit.item case final _Day day) {
      return Text(
        '${day.date.day}/${day.date.month}\n'
        'Open ${day.open.toStringAsFixed(2)}\n'
        'High ${day.high.toStringAsFixed(2)}\n'
        'Low ${day.low.toStringAsFixed(2)}\n'
        'Close ${day.close.toStringAsFixed(2)}',
      );
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: () => setState(() => _days = _newDays()),
              icon: const Icon(Icons.shuffle),
              label: const Text('New prices'),
            ),
            SegmentedButton<CandlestickStyle>(
              segments: const [
                ButtonSegment(
                  value: CandlestickStyle.candle,
                  label: Text('Candles'),
                ),
                ButtonSegment(
                  value: CandlestickStyle.ohlc,
                  label: Text('OHLC'),
                ),
              ],
              selected: {_style},
              showSelectedIcon: false,
              onSelectionChanged: (selected) =>
                  setState(() => _style = selected.single),
            ),
            Text(
              'ACME, summer 2026 (made-up prices)',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
        const SizedBox(height: 16),
        Expanded(
          child: Chart(
            coord: Cartesian(x: TimeScale.auto(), y: LinearScale.auto()),
            axes: const [
              CartesianAxis.bottom(),
              CartesianAxis.left(title: 'Price', grid: true),
            ],
            transition: const ChartTransition(
              duration: Duration(milliseconds: 700),
            ),
            interactive: true,
            tooltipBuilder: _tooltip,
            layers: [
              CandlestickLayer.from(
                _days,
                key: 'ACME',
                x: (day) => day.date,
                open: (day) => day.open,
                high: (day) => day.high,
                low: (day) => day.low,
                close: (day) => day.close,
                style: _style,
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
