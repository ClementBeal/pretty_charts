import 'package:material_ui/material_ui.dart';

import 'bubble_screen.dart';
import 'contour_screen.dart';
import 'dashboard_screen.dart';
import 'dependency_wheel_screen.dart';
import 'distributions_screen.dart';
import 'dot_plot_screen.dart';
import 'finance_screen.dart';
import 'flows_screen.dart';
import 'growth_screen.dart';
import 'line_and_scatter_screen.dart';
import 'monthly_weather_screen.dart';
import 'pie_screen.dart';
import 'scatter_3d_screen.dart';
import 'soil_screen.dart';
import 'statistics_screen.dart';
import 'surface_screen.dart';
import 'treemap_screen.dart';
import 'vector_fields_screen.dart';

void main() => runApp(const Example2App());

class Example2App extends StatelessWidget {
  const Example2App({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Pretty Charts',
    home: DefaultTabController(
      length: 18,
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
              Tab(text: 'Surface 3D'),
              Tab(text: 'Scatter 3D'),
              Tab(text: 'Statistics'),
              Tab(text: 'Distributions'),
              Tab(text: 'Finance'),
              Tab(text: 'Flows'),
              Tab(text: 'Vector fields'),
              Tab(text: 'Dashboard'),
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
            SurfaceScreen(),
            Scatter3DScreen(),
            StatisticsScreen(),
            DistributionsScreen(),
            FinanceScreen(),
            FlowsScreen(),
            VectorFieldsScreen(),
            DashboardScreen(),
          ],
        ),
      ),
    ),
  );
}
