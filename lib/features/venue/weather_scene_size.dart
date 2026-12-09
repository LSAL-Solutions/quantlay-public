import 'dart:math' as math;

import '../../theme/quantlay_hero_header_theme.dart';

/// The three scene contexts share one set of content floors. A slate card is
/// always a card; only the full reader interpolates its extent while scrolling.
enum WeatherSceneSize { full, card, strip }

class WeatherSceneLayout {
  const WeatherSceneLayout(
    this.height, {
    this.size = WeatherSceneSize.full,
    this.keepStageControls = false,
    this.theme = const QuantlayHeroHeaderTheme(),
  });
  static const fullHeight = 250.0;
  static const cardHeight = 92.0;
  static const stripHeight = 40.0;
  static const identityHeight = 32.0;
  static const collapseDistance = 200.0;
  static const chipsFloor = 72.0;
  static const seamFloor = 64.0;
  static const conditionsFloor = 56.0;
  static const loopsFloor = 48.0;

  factory WeatherSceneLayout.scrolled(
    double offset, {
    QuantlayHeroHeaderTheme theme = const QuantlayHeroHeaderTheme(),
  }) => WeatherSceneLayout(
    theme.fullHeight -
        (theme.fullHeight - theme.stripHeight) *
            (offset / theme.collapseDistance).clamp(0.0, 1.0),
    keepStageControls: true,
    theme: theme,
  );

  final QuantlayHeroHeaderTheme theme;
  final double height;
  final WeatherSceneSize size;
  // The game reader retains the controls by request. They reflow into the
  // compact header, keeping 44px targets instead of shrinking the icons.
  final bool keepStageControls;
  double extent({required bool narrow}) {
    if (!keepStageControls || !weather) return height;
    final minimum = theme.compactExtent(narrow: narrow);
    return minimum +
        (theme.fullHeight - minimum) *
            ((height - theme.stripHeight) /
                    (theme.fullHeight - theme.stripHeight))
                .clamp(0.0, 1.0);
  }

  bool get weather => height > identityHeight;
  bool get chips =>
      size == WeatherSceneSize.full &&
      (keepStageControls ? weather : height >= chipsFloor);
  bool get fullConditions => height >= conditionsFloor;
  bool get replay =>
      size == WeatherSceneSize.full && height >= (theme.reader ? 108 : 128);
  double get crest => height >= (theme.reader ? 108 : 128)
      ? theme.fullCrest
      : height >= conditionsFloor
      // A scrolling scene never shrinks its mark on the way to the strip.
      ? (keepStageControls
            ? math.max(theme.cardCrest, theme.stripCrest)
            : theme.cardCrest)
      : theme.stripCrest;

  /// Below the conditions floor the identity is the crest alone: the team
  /// code falls away and the mark takes the strip's size.
  bool get markOnly => height < conditionsFloor;
  double get stripMix =>
      ((seamFloor - height) / (seamFloor - theme.stripHeight)).clamp(0.0, 1.0);
  double get marksOpacity => size == WeatherSceneSize.strip
      ? 0
      : ((height - loopsFloor) / loopsFloor).clamp(0.0, 1.0);
  double get seamLimit {
    if (size == WeatherSceneSize.strip || height < seamFloor) return 0;
    if (size == WeatherSceneSize.card) return 4;
    final depth =
        16 *
        ((height - seamFloor) / (theme.fullHeight - seamFloor)).clamp(0.0, 1.0);
    // A sub-pixel/shallow wobble reads as a rendering error, not a horizon.
    return depth < 2 ? 0 : math.min(16, depth);
  }
}
