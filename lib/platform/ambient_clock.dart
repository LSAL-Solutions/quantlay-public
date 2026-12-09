import 'dart:async';

import 'package:flutter/widgets.dart';

import 'main_thread_decode.dart';

/// One clock for the ambient loops a phone draws: a sky's weather, a live
/// pip's pulse, a running readout's breath, the masthead's field. Each used
/// to ask for every frame on its own, sixty a second, and the web redraws
/// the whole screen for every frame it is asked for: a phone left on a page
/// in a live week ran hot. On a phone they share one tick at [interval], so
/// the screen is drawn at most that often for all of them together; a
/// desktop keeps each loop on its own ticker.
abstract final class AmbientClock {
  /// Film's rate: a slow loop still reads as motion, never as steps.
  static const interval = Duration(microseconds: 41667);

  /// Whether ambient loops share this clock: a phone's browser.
  static bool get shared => MainThreadDecode.limited;

  static final _ticks = <VoidCallback>[];
  static final _clock = Stopwatch();
  static Timer? _timer;

  /// Time on the shared clock. It runs on between users, so a loop that
  /// resumes measures its own span from when it started.
  static Duration get elapsed => _clock.elapsed;

  /// Calls [tick] on every shared tick until [remove]d.
  static void add(VoidCallback tick) {
    if (!_ticks.contains(tick)) _ticks.add(tick);
    _clock.start();
    _timer ??= Timer.periodic(interval, (_) {
      for (final tick in List.of(_ticks)) {
        tick();
      }
    });
  }

  static void remove(VoidCallback tick) {
    _ticks.remove(tick);
    if (_ticks.isEmpty) {
      _timer?.cancel();
      _timer = null;
    }
  }

  /// Whether [context]'s box is drawn on screen now: a loop scrolled out of
  /// view is not redrawn for a tick that nobody can see.
  static bool onScreen(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    // The page's own view, read without a dependency: this runs on a tick.
    final view = WidgetsBinding.instance.platformDispatcher.implicitView;
    if (view == null) return true;
    final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
    return (box.localToGlobal(Offset.zero) & box.size).overlaps(screen);
  }

  /// A repeating there-and-back loop's value at [elapsed] (what
  /// `repeat(reverse: true)` gives an animation of [half] each way): from 1
  /// down to 0 and back.
  static double pingPong(Duration elapsed, Duration half) {
    final phase = (elapsed.inMicroseconds / half.inMicroseconds) % 2;
    return phase <= 1 ? 1 - phase : phase - 1;
  }
}
