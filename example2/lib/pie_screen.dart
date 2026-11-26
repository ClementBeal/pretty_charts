import 'package:material_ui/material_ui.dart';
import 'package:pretty_charts/pretty_charts_next.dart';

/// The expenses of a household over a few months, as slices of a pie.
///
/// - "Next month": the slices grow and shrink, and a new expense comes in
///   some months;
/// - "Donut" / "Pie": the hole opens and closes;
/// - "Stacked bar" / "Pie": the pie unrolls into a bar of 100 %, and rolls
///   back up;
/// - click or tap a slice to pull it out of the pie, again to put it back;
/// - drag to turn the pie, hover a slice for its amount.
class PieScreen extends StatefulWidget {
  const PieScreen({super.key});

  @override
  State<PieScreen> createState() => _PieScreenState();
}

typedef _Expense = ({String category, double amount, Color color});

class _PieScreenState extends State<PieScreen> {
  var _month = 0;
  var _donut = true;
  var _pie = true;

  /// The categories of the slices pulled out.
  final _pulledOut = <String>{};

  static const _months = ['January', 'February', 'March', 'April'];

  /// Made-up amounts, in euros, one per month.
  static const _amounts = {
    'Rent': (Color(0xFF8DA0CB), [950.0, 950.0, 950.0, 980.0]),
    'Food': (Color(0xFF66C2A5), [420.0, 380.0, 460.0, 400.0]),
    'Transport': (Color(0xFFFC8D62), [120.0, 180.0, 90.0, 150.0]),
    'Leisure': (Color(0xFFE78AC3), [150.0, 90.0, 260.0, 110.0]),
    // Only some months.
    'Travel': (Color(0xFFA6D854), [0.0, 0.0, 540.0, 0.0]),
    'Health': (Color(0xFFFFD92F), [60.0, 200.0, 40.0, 80.0]),
  };

  List<_Expense> get _expenses => [
    for (final MapEntry(key: category, value: (color, amounts))
        in _amounts.entries)
      if (amounts[_month] > 0)
        (category: category, amount: amounts[_month], color: color),
  ];

  static Widget _tooltip(BuildContext context, ChartHit hit) {
    final expense = hit.item! as _Expense;
    return Text('${expense.category}: ${expense.amount.round()} €');
  }

  static String _percent(String name, double value, double share) =>
      '${(share * 100).round()} %';

  @override
  Widget build(BuildContext context) {
    final expenses = _expenses;
    final total = expenses.fold(0.0, (sum, e) => sum + e.amount);
    final layers = [
      PieLayer.from(
        expenses,
        key: 'expenses',
        value: (expense) => expense.amount,
        name: (expense) => expense.category,
        color: (expense) => expense.color,
        hole: _donut ? 0.5 : 0,
        label: _percent,
        pulledOut: _pulledOut,
      ),
    ];
    return Padding(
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
                onPressed: () =>
                    setState(() => _month = (_month + 1) % _months.length),
                icon: const Icon(Icons.skip_next),
                label: const Text('Next month'),
              ),
              FilledButton.tonalIcon(
                onPressed: () => setState(() => _donut = !_donut),
                icon: const Icon(Icons.donut_large),
                label: Text(_donut ? 'Pie' : 'Donut'),
              ),
              FilledButton.tonalIcon(
                onPressed: () => setState(() => _pie = !_pie),
                icon: Icon(_pie ? Icons.view_week : Icons.pie_chart),
                label: Text(_pie ? 'Stacked bar' : 'Pie'),
              ),
              Text(
                '${_months[_month]}: ${total.round()} € (made-up data)',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: 12),
          ChartLegend(layers: layers),
          const SizedBox(height: 8),
          Expanded(
            child: Chart(
              coord: _pie
                  ? const Polar(
                      angle: LinearScale(0, 1),
                      // Room for the slices pulled out.
                      radius: LinearScale(0, 1.08),
                    )
                  // The bar in the middle third of the height.
                  : const Cartesian(
                      x: LinearScale(0, 1),
                      y: LinearScale(-1, 2),
                    ),
              transition: const ChartTransition(
                duration: Duration(milliseconds: 1000),
              ),
              interactive: true,
              tooltipBuilder: _tooltip,
              onSelected: (hit) {
                if (hit?.item case final _Expense expense) {
                  setState(() {
                    if (!_pulledOut.remove(expense.category)) {
                      _pulledOut.add(expense.category);
                    }
                  });
                }
              },
              layers: layers,
            ),
          ),
        ],
      ),
    );
  }
}
