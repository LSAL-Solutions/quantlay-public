import 'dart:js_interop';

@JS('quantlayTrail')
external JSFunction? get _trail;

/// A step the boot reached, written by the page's own recorder (index.html)
/// into storage that survives a kill, so the recovery page can say where the
/// last session stopped. Silent when the page has no recorder.
void bootTrail(String step) {
  try {
    _trail?.callAsFunction(null, step.toJS);
  } catch (_) {
    // A trail is a diagnostic; it never stops the boot.
  }
}

@JS('quantlayGauge')
external set _gauge(JSString value);

/// What the app holds right now, read by the page's heartbeat beside its own
/// canvas memory, so a recovery page can show what grew before a kill.
void bootGauge(String value) {
  try {
    _gauge = value.toJS;
  } catch (_) {
    // A gauge is a diagnostic; it never stops the app.
  }
}

@JS('quantlayFrameAt')
external set _frameAt(JSNumber value);

final _afterFrame = <String>[];

/// A step to record once the next frame has been drawn.
void bootTrailAfterFrame(String step) => _afterFrame.add(step);

/// A frame was drawn: the page's watchdog keeps its time, and the steps
/// waiting on it are recorded.
void bootFrame() {
  try {
    _frameAt = DateTime.now().millisecondsSinceEpoch.toJS;
  } catch (_) {
    // A diagnostic never stops a frame.
  }
  if (_afterFrame.isEmpty) return;
  final steps = [..._afterFrame];
  _afterFrame.clear();
  steps.forEach(bootTrail);
}
