# Pretty Charts demo

Every kind of chart of `package:pretty_charts`, one per tab, with buttons to
change their data and see them animate.

```bash
cd example
flutter run -d macos   # or -d chrome
```

## Benchmark

Draws lines and scatters of 1,000 to 100,000 points while zooming, animating
and morphing into polar, then prints the frame times and quits. Run it in
profile mode, which performs like release but still reports timings:

```bash
cd example
flutter run --profile -d macos -t lib/benchmark.dart
```
