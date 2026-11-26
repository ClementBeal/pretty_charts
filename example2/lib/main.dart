import 'package:material_ui/material_ui.dart';

import 'line_and_scatter_screen.dart';
import 'monthly_temperatures_screen.dart';

void main() => runApp(const Example2App());

class Example2App extends StatelessWidget {
  const Example2App({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'pretty_charts next',
    home: DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('pretty_charts next'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Line + scatter'),
              Tab(text: 'Polar'),
            ],
          ),
        ),
        body: const TabBarView(
          // Swiping would steal the drags that pan the chart.
          physics: NeverScrollableScrollPhysics(),
          children: [LineAndScatterScreen(), MonthlyTemperaturesScreen()],
        ),
      ),
    ),
  );
}
