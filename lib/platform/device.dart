import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'device_stub.dart'
    if (dart.library.js_interop) 'device_web.dart'
    as display;

/// What the hardware allots, never what to draw: layout asks the width.
///
/// An iPad is a desktop for space and a phone for memory. Flutter's web
/// engine reads a touch "Mac" as iOS, so an iPad answers every question here
/// as a phone does, at any width and in any split.
/// Branches here are named for what they decide (a finger's target, a
/// phone's memory, the screen owned), never for a platform: the platform
/// is one input to them. The site's width classes live apart:
/// [QPageWidth] for page layout, `QCompact` for the compact shell,
/// `QuantlayPresentation` for a widget's own frame; new code reads the
/// presentation.
abstract final class QDevice {
  /// A phone's memory terms: iOS and Android reap a tab alike, and a wide
  /// window adds no memory. One population per side; the fan is built inline
  /// only while the app owns the whole screen.
  static bool get phoneMemory =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android;

  /// A finger, not a pointer: 48px targets (M3) at every width, however wide the
  /// layout, and anything a hover would reveal is revealed by a first tap.
  static bool get touch => phoneMemory;

  /// The least touch target: phone sizing on every width of a touch screen.
  static const target = 48.0;

  /// A row or control's height on this device: its own on a desktop, never
  /// under [target] under a finger.
  static double atLeast(double height) =>
      touch && height < target ? target : height;

  /// The app has the display to itself: no split view, no slide over. A
  /// desktop always does for this purpose; its memory is not a phone's.
  static bool ownsScreen(BuildContext context) =>
      !phoneMemory || display.ownsScreen(MediaQuery.sizeOf(context).width);

  /// The fan draws inline only in the desktop layout and, on a phone's
  /// memory, only when the app owns the screen: sharing the display means
  /// sharing the memory. Otherwise it waits behind an explicit open.
  static bool fanInline(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= QPageWidth.desktopFrom &&
      ownsScreen(context);

  /// The bottom inset the hardware keeps (the home indicator), which the web
  /// engine never reports as padding.
  static double get bottomInset => display.bottomInset();

  /// The notch's sides in landscape, once the page reaches under it.
  static (double, double) get sideInsets => display.sideInsets();
}

/// The hardware's bottom inset (the home indicator, along the bottom edge in
/// landscape too) as the app's padding. The web engine never reports it, so
/// without this every SafeArea, and the ask pill above all, would sit on it.
/// One structure always, so a changed inset never remounts the app.
class QDeviceInsets extends StatelessWidget {
  const QDeviceInsets({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final bottom = QDevice.bottomInset;
    final (left, right) = QDevice.sideInsets;
    var data = media;
    if (bottom > media.viewPadding.bottom) {
      data = data.copyWith(
        padding: data.padding.copyWith(
          bottom: bottom > data.padding.bottom ? bottom : data.padding.bottom,
        ),
        viewPadding: data.viewPadding.copyWith(bottom: bottom),
      );
    }
    if (left > media.viewPadding.left || right > media.viewPadding.right) {
      data = data.copyWith(
        padding: data.padding.copyWith(
          left: left > data.padding.left ? left : data.padding.left,
          right: right > data.padding.right ? right : data.padding.right,
        ),
        viewPadding: data.viewPadding.copyWith(
          left: left > data.viewPadding.left ? left : data.viewPadding.left,
          right: right > data.viewPadding.right
              ? right
              : data.viewPadding.right,
        ),
      );
    }
    return MediaQuery(data: data, child: child);
  }
}

/// Layout follows the width, never the device: below 820 the phone layout
/// exactly; 820 to 1100 one column, stacked, with the phone's density and
/// the fan on request; from 1100 the desktop layout. Split view changes the
/// width without changing the device.
enum QPageWidth {
  phone,
  stacked,
  desktop;

  static const stackedFrom = 820.0, desktopFrom = 1100.0;
  static QPageWidth of(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return width < stackedFrom
        ? phone
        : width < desktopFrom
        ? stacked
        : desktop;
  }

  /// Numeric columns a market row carries at this width: four on the
  /// desktop, three stacked, two on a phone. A dropped column moves into the
  /// row's own expand; it never vanishes.
  int get marketColumns => switch (this) {
    phone => 2,
    stacked => 3,
    desktop => 4,
  };
}
