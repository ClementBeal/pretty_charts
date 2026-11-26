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
- dashboards: `GaugeLayer`, `FunnelLayer`, `CalendarHeatmapLayer`
- axes, grids, a `ChartLegend`, a `ColorBar` and color scales
- zoom and pan, tooltips, taps on the data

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