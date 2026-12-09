import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Milliseconds from navigation to the first frame, from the mark the boot
/// page records when the first frame arrives; 0 when it was not recorded.
double timeToFirstFrameMs() {
  final entries = web.window.performance
      .getEntriesByName('quantlay:first-frame')
      .toDart;
  return entries.isEmpty ? 0 : entries.first.startTime;
}
