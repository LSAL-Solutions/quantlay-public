# Measured release performance

Measured 2026-09-19T02:29:33.525Z; Flutter web release, Chromium 153.0.8010.12, Linux headless software rendering. This is one diagnostic run, not a representative device benchmark. The [budget](performance-budget.md) was recorded before the run. [Raw measurements](performance-release.json) and [lifecycle/gesture evidence](chart-input-and-lifecycle.json) are retained.

| Measurement | Observed | Budget result |
| --- | --- | --- |
| Synchronous renderer mount | 9.8, 8.8, 10.3, 8.6 ms | Within 100 ms target |
| Synchronous JS renderer update | 0–2.7 ms | Diagnostic; excludes Flutter/UI work |
| DOM input timestamp to changed chart paint | 264.8, 153.8, 106.7, 91.7 ms | **3 of 4 exceed 100 ms** |
| Playwright action to observed result | 450.1, 370.6, 285.3, 308.1 ms | Includes automation overhead |
| Settled renderer | One view, 5 geometries, 512 paths, 2,560 segments | Exact 8,192-path aggregates unchanged |
| Idle chart work | Frame counter remains 1 during 90 RAF samples | Pass: no idle render loop |
| After scrolling beyond 64 px overscan | 5 created, 5 disposed, 0 live views | Pass: offscreen trajectory surface released |
| RAF sample | Median 16.7 ms; max 16.8 ms | Not Flutter raster/GPU certification |
| Main-thread long tasks | 25, maximum 2038 ms | Cold-load/interaction work remains |
| JS heap proxy | 91.7 MB used / 157.0 MB allocated | Not native/Flutter allocation totals |

The touch swipe moved the page without selecting a trajectory. Browser Back dismissed the expanded chart into the same game. Disposal and state-retention checks pass. The warm selection target is not consistently met: this audit does **not** claim completed performance optimization or device certification. Profile cold-load tasks and the Flutter input/layout/paint path on representative iOS Safari and Android Chrome hardware before changing the stable draw cap.
