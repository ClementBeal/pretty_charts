## Unreleased

A new API replaces the one of the first release, whose widgets
(`LinePlot`, `PiePlot`, `TreeMapChart`…) are removed.

A `Chart` draws layers of data in a coordinate system, with axes around
them, and animates every change:

- coords: `Cartesian`, `Polar`, `Ternary`, morphing into one another
- scales: linear, logarithmic, time, categories, fitted to the data or not
- layers: `LineLayer`, `ScatterLayer`, `BubbleLayer`, `BarLayer`,
  `PolygonLayer`, `TextLayer`, `PieLayer`, `TreemapLayer`,
  `DependencyWheelLayer`, `ContourLayer`
- statistics: `HistogramLayer`, `BoxPlotLayer`, `ErrorBarLayer`,
  `AreaLayer`, `StackedAreaLayer`, `ViolinLayer`, `DensityLayer` (and
  `kernelDensityOf`), `Histogram2DLayer`, `HexbinLayer`
- finance: `CandlestickLayer`, as candles or OHLC bars
- hierarchies and flows: `SunburstLayer` (an icicle chart in a
  `Cartesian`), `SankeyLayer`
- vector fields: `QuiverLayer`, `StreamlineLayer`
- 3D: `Cartesian3D`, whose camera can be kept in bounds, with
  `SurfaceLayer` (over a rectangle or any other shape), `Scatter3DLayer` and
  `Line3DLayer`
- dashboards: `GaugeLayer`, `FunnelLayer`, `CalendarHeatmapLayer`
- axes, grids, a `ChartLegend` whose long labels wrap, a `ColorBar` and color scales
- zoom and pan, or pan only with `zoomable: false`, tooltips, taps on the
  data, `onHovered`
- `plotAspectRatio`, a plot area of fixed proportions
- `ChartTheme.fontFamily`, the font of the texts, and a `theme` for the
  `ColorBar`

## 0.0.1-dev.1

First dev release of the Pretty Charts package

It can render :

- Pie Plot
- Line Plot
- Bar Plot
- Bubble Chart
- Scatter Plot
- Dependency Wheel
- Ternary Plot
- Treemap Chart
- Dot Chart
- Contour Plot

The first rendering is animated excepting for the contour plot.
There's no interaction yet.