import 'package:web/web.dart' as web;

/// The page has the display to itself when its width reaches the screen's
/// long side (landscape) or its short side (portrait): iPadOS reports the
/// screen in portrait terms in either orientation, and a split view or
/// slide over is always narrower.
bool ownsScreen(double width) {
  final screen = web.window.screen;
  final long = screen.width > screen.height ? screen.width : screen.height;
  final short = screen.width > screen.height ? screen.height : screen.width;
  final landscape = web.window.innerWidth > web.window.innerHeight;
  return width >= (landscape ? long : short) - 2;
}

web.HTMLElement? _probe;
(int, int, (double, double, double))? _read;

/// The CSS safe-area bottom inset, read from a probe that pads itself by
/// env(safe-area-inset-bottom), once per window size. Zero where the browser
/// keeps content clear of the home indicator itself.
double bottomInset() => _insets().$3;

/// The left and right safe-area insets: the notch's sides in landscape,
/// once the page reaches under it (`viewport-fit=cover`).
(double, double) sideInsets() {
  final (left, right, _) = _insets();
  return (left, right);
}

(double, double, double) _insets() {
  final width = web.window.innerWidth, height = web.window.innerHeight;
  if (_read case (final w, final h, final insets) when w == width && h == height) {
    return insets;
  }
  final insets = _measure();
  _read = (width, height, insets);
  return insets;
}

(double, double, double) _measure() {
  final probe = _probe ??= (web.document.createElement('div') as web.HTMLElement)
    ..style.setProperty('position', 'fixed')
    ..style.setProperty('visibility', 'hidden')
    ..style.setProperty('pointer-events', 'none')
    ..style.setProperty('padding-left', 'env(safe-area-inset-left, 0px)')
    ..style.setProperty('padding-right', 'env(safe-area-inset-right, 0px)')
    ..style.setProperty('padding-bottom', 'env(safe-area-inset-bottom, 0px)');
  if (!probe.isConnected) web.document.body?.append(probe);
  final style = web.window.getComputedStyle(probe);
  double px(String value) => double.tryParse(value.replaceAll('px', '')) ?? 0;
  return (px(style.paddingLeft), px(style.paddingRight), px(style.paddingBottom));
}
