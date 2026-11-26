import 'package:material_ui/material_ui.dart';

import 'growth_screen.dart';
import 'line_and_scatter_screen.dart';
import 'monthly_weather_screen.dart';

void main() => runApp(const Example2App());

class Example2App extends StatelessWidget {
  const Example2App({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'pretty_charts next',
    home: DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('pretty_charts next'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Line + scatter'),
              Tab(text: 'Weather'),
              Tab(text: 'Growth'),
            ],
          ),
        ),
        body: const TabBarView(
          // Swiping would steal the drags that pan the chart.
          physics: NeverScrollableScrollPhysics(),
          children: [
            LineAndScatterScreen(),
            MonthlyWeatherScreen(),
            GrowthScreen(),
          ],
        ),
      ),
    ),
  );
}
