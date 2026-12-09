# Adaptation performance budget

Recorded before the release measurement run, 19 September 2026 UTC.

- Compact page: at most one mounted trajectory renderer. Release its GPU geometry when the plot leaves the viewport, becomes covered by another route, or is disposed.
- Settled, visible chart: zero additional renderer frames during a 500 ms idle interval. No ambient frame loop.
- Warm chart selection: target 100 ms from an input action to the updated rendered state. Browser automation overhead is included in end-to-end timings and reported separately from synchronous renderer mount cost.
- Plot mount: target 100 ms of synchronous main-thread work after data is available.
- Frame sampling: report measured requestAnimationFrame intervals and long tasks over 50 ms. A 60 Hz target allows 16.7 ms per frame; use actual device refresh for device acceptance. Headless RAF measurements cannot certify Flutter raster/GPU frame time or phone smoothness.
- Retain the existing stable 512-path paint sample and exact 8,192-path aggregate population. No sample-cap change without real-device profiling. Renderer geometry, JS heap (if available), and mount/dispose counts are measured proxies, not native allocation totals.

Real iOS/Android hardware, native builds, browser address-bar collapse and system edge/predictive Back need separate physical-device verification.
