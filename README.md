> [!IMPORTANT]
> It's still in progress, and the API might change.

# Pretty Charts

Pretty Charts is a chart library that aims to provide to the Flutter community charts like Matplotlib or Plotly.

Working on Android, iOS, Web, Desktop

## Demo

[Demo](https://pretty-charts.pages.dev/)

Or clone the project and run the example:

```bash
git clone https://github.com/ClementBeal/pretty_charts.git
cd pretty_charts/
cd example
flutter run
```

> [!CAUTION]
> There's a bug with Firefox making the rendering very slow. Use the demo with a Chromium-based browser instead.

## Getting started

A `Chart` draws layers of data in a coordinate system, with axes around them:

```dart
import 'package:pretty_charts/pretty_charts.dart';

final layers = [
  LineLayer(key: 'paris', label: 'Paris', x: years, y: temperatures, color: Colors.blue),
  ScatterLayer(key: 'measures', x: years, y: measures, color: Colors.blue),
];

Column(children: [
  ChartLegend(layers: layers),
  Expanded(
    child: Chart(
      coord: Cartesian(x: LinearScale.auto(), y: LinearScale.auto()),
      axes: [CartesianAxis.bottom(title: 'Year'), CartesianAxis.left(grid: true)],
      layers: layers,
      interactive: true,
      tooltipBuilder: (context, hit) => Text('${hit.x}: ${hit.y}'),
    ),
  ),
])
```

- **Layers** turn data into marks: a line chart and a scatter chart are two
  layers, and they stack in the same chart. Most layers take lists of values,
  or a list of your own objects with `.from(items, x: …, y: …)`.
- **Coords** place the data: `Cartesian` (with linear, logarithmic, time or
  category scales), `Polar`, `Ternary`. The same layers drawn in a `Polar`
  instead of a `Cartesian` turn a line into a radar, a stacked bar into a pie.
- **Every change is animated**: new data, new scales, another coord, the
  marks move to their new place.
- With `interactive`, drag to pan, pinch or scroll to zoom, double-tap to go
  back. With `tooltipBuilder` and `onSelected`, hover or tap the data.

## Available charts

| Chart            | Layer                  | Coord                           |
| ---------------- | ---------------------- | ------------------------------- |
| Line             | `LineLayer`            | `Cartesian`, `Polar` (radar)    |
| Scatter          | `ScatterLayer`         | `Cartesian`, `Polar`, `Ternary` |
| Bubble           | `BubbleLayer`          | `Cartesian`                     |
| Bar              | `BarLayer`             | `Cartesian`, `Polar`            |
| Pie, donut       | `PieLayer`             | `Polar`                         |
| Dot plot         | `ScatterLayer`         | `Cartesian` with `CategoryScale` |
| Ternary plot     | `PolygonLayer`, `ScatterLayer` | `Ternary`               |
| Treemap          | `TreemapLayer`         | `Cartesian`                     |
| Dependency wheel | `DependencyWheelLayer` | `Polar`                         |
| Contour plot     | `ContourLayer`         | `Cartesian`                     |

Texts can be written at data points with a `TextLayer`.
