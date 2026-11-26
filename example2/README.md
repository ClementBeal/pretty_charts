# example2

Playground for the new pretty_charts API (`package:pretty_charts/pretty_charts_next.dart`).

```bash
cd example2
flutter run -d macos   # or -d chrome
```

## Benchmark

Draws lines and scatters of 1,000 to 100,000 points while zooming, animating
and morphing into polar, then prints the frame times and quits. Run it in
profile mode, which performs like release but still reports timings:

```bash
cd example2
flutter run --profile -d macos -t lib/benchmark.dart
```
