import 'package:material_ui/material_ui.dart';

import 'bubble_screen.dart';
import 'contour_screen.dart';
import 'dependency_wheel_screen.dart';
import 'dot_plot_screen.dart';
import 'growth_screen.dart';
import 'line_and_scatter_screen.dart';
import 'monthly_weather_screen.dart';
import 'pie_screen.dart';
import 'soil_screen.dart';
import 'treemap_screen.dart';

void main() => runApp(const Example2App());

class Example2App extends StatelessWidget {
  const Example2App({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Pretty Charts',
    home: DefaultTabController(
      length: 10,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Pretty Charts'),
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Line + scatter'),
              Tab(text: 'Weather'),
              Tab(text: 'Growth'),
              Tab(text: 'Bubbles'),
              Tab(text: 'Soil'),
              Tab(text: 'Pie'),
              Tab(text: 'Dot plot'),
              Tab(text: 'Treemap'),
              Tab(text: 'Dependency wheel'),
              Tab(text: 'Contour'),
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
            BubbleScreen(),
            SoilScreen(),
            PieScreen(),
            DotPlotScreen(),
            TreemapScreen(),
            DependencyWheelScreen(),
            ContourScreen(),
          ],
        ),
      ),
    ),
  );
}
