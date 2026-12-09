/// A step the boot reached. The page keeps the trail across a kill so the
/// recovery page can say where the last session stopped; off the web there
/// is no page, so there is nothing to keep.
void bootTrail(String step) {}

/// What the app holds right now, for the page's heartbeat; off the web there
/// is no page to read it.
void bootGauge(String value) {}

/// A step to record once the next frame has been drawn; off the web there is
/// nothing to keep it.
void bootTrailAfterFrame(String step) {}

/// A frame was drawn; off the web there is no watchdog to tell.
void bootFrame() {}
