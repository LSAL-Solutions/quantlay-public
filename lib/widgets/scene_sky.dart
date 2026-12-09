import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// The game page's sky running up behind a phone's chrome in the iOS app
/// (owner 2026-10-17: "extend the scene on ios and use liquid glass for the
/// team tiles … above"): the scene says the colours along its top edge and
/// how much of it still shows, and the shell paints them behind the status
/// bar, the nav bar and the games strip, whose tiles turn to glass over it.
/// Once the page has scrolled the scene away, the status bar keeps it in
/// miniature ([mini]).
@immutable
class SceneSky {
  const SceneSky({
    required this.top,
    required this.shown,
    this.mini,
    this.drawn,
    this.band,
  });

  /// The sky's colour along the scene's top edge, from its start to its end.
  final List<Color> top;

  /// How much of the scene still shows: 1 whole, 0 closed into its band.
  final double shown;

  /// The scene itself in miniature, its sky and its marks at whatever size
  /// it is given (owner 2026-10-17: "on scroll move a scene here in a mini
  /// form").
  final Widget? mini;

  /// What [mini] draws, the game and its conditions, so that two skies
  /// tell apart by more than their colours.
  final Object? drawn;

  /// What a page with no scene to keep in miniature (the week) pins in its
  /// place once its head has scrolled away.
  final SceneBand? band;

  /// This sky with [shown] of the scene still showing.
  SceneSky showing(double shown) => SceneSky(
    top: top,
    shown: shown,
    mini: mini,
    drawn: drawn,
    band: band,
  );

  /// The sky across the chrome: the scene's own top edge, carried up.
  Gradient get gradient => LinearGradient(colors: top);

  /// The sky reads as dark: what rides it takes the dark appearance.
  bool get dark {
    final mean = top.fold(0.0, (sum, c) => sum + c.computeLuminance()) /
        top.length;
    // The luminance where white and carbon read equally on it.
    return mean < .179;
  }

  @override
  bool operator ==(Object other) =>
      other is SceneSky &&
      listEquals(other.top, top) &&
      other.shown == shown &&
      other.drawn == drawn &&
      other.band == band;

  @override
  int get hashCode => Object.hash(Object.hashAll(top), shown, drawn, band);
}

/// The band a page pins under the status bar once its head has scrolled
/// away, as a game page keeps its scene in miniature over its scoreboard
/// (owner 2026-10-21: the week's pinned header "is weak compared to the game
/// page … match the energy not the design"). Its [field] runs across the
/// status bar and the collapsed title beneath it as one piece, deeper at its
/// two ends as a field's end zones are; a [line] runs through the title's
/// row, centred between the title and the help; the bar takes the band's
/// own short [title] where it has one.
@immutable
class SceneBand {
  const SceneBand({required this.field, this.line, this.title, this.says});
  final Color field;
  final Widget? line;
  final String? title;

  /// What [line] says (where the page is), so that two bands tell apart by
  /// more than their colours.
  final Object? says;

  /// The field across, its ends deeper: across only, so the status bar's
  /// and the title's grounds meet with no line.
  Gradient get gradient {
    final tone = HSLColor.fromColor(field);
    final end = tone.withLightness(tone.lightness * .78).toColor();
    return LinearGradient(colors: [end, field, field, end]);
  }

  /// The band's ground at whatever size it is given.
  Widget get ground =>
      DecoratedBox(decoration: BoxDecoration(gradient: gradient));

  /// The band reads as dark: what rides it takes the dark appearance.
  bool get dark => field.computeLuminance() < .179;

  @override
  bool operator ==(Object other) =>
      other is SceneBand &&
      other.field == field &&
      other.title == title &&
      other.says == says;

  @override
  int get hashCode => Object.hash(field, title, says);
}

/// Where a game page's scene finds the shell's sky to write to: none off the
/// phone shell, and none while the game page is not the one shown (a page
/// fading out writes nothing).
class QSceneSky extends InheritedWidget {
  const QSceneSky({super.key, required this.sky, required super.child});
  final ValueNotifier<SceneSky?>? sky;
  static ValueNotifier<SceneSky?>? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<QSceneSky>()?.sky;
  @override
  bool updateShouldNotify(QSceneSky old) => sky != old.sky;
}

/// Where a page pins its [SceneBand] where no sky runs up behind the chrome
/// (the web at any width, and wherever the iOS app's glass is off): the shell
/// shows it in the collapsed title once the page's head has scrolled away, as
/// the iOS app shows the band its sky carries (owner 2026-10-22: the
/// redesign "was for both mobile and desktop"). None while the page is not
/// the one shown.
class QPageBand extends InheritedWidget {
  const QPageBand({super.key, required this.band, required super.child});
  final PageBandNotifier? band;
  static PageBandNotifier? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<QPageBand>()?.band;
  @override
  bool updateShouldNotify(QPageBand old) => band != old.band;
}

/// The band a page has pinned ([QPageBand]), which knows once it is [gone]:
/// a page pins and unpins after the frame, which can outlive the shell.
class PageBandNotifier extends ValueNotifier<SceneBand?> {
  PageBandNotifier() : super(null);
  bool _gone = false;
  bool get gone => _gone;
  @override
  void dispose() {
    _gone = true;
    super.dispose();
  }
}

/// The games strip is riding a scene's sky: its tiles are glass panes in
/// one shared layer rather than raised tiles on a tray.
class QSkyGlass extends InheritedWidget {
  const QSkyGlass({super.key, required super.child});

  /// How much of its ground a tile's pane carries over the sky: the chosen
  /// game's the brightest, the rest a wash; both glass the sky shows through.
  /// The chosen pane's carbon reads at 5.9:1 over the night sky, the darkest
  /// it rides (measured on the simulator 2026-10-22).
  static const chosen = .40, pane = .22;
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QSkyGlass>() != null;
  @override
  bool updateShouldNotify(QSkyGlass old) => false;
}

/// What rides a scene's sky (the phone's nav bar over a game page in the
/// iOS app) paints no ground of its own: the sky is its ground.
class QOnSky extends InheritedWidget {
  const QOnSky({super.key, required super.child});
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<QOnSky>() != null;
  @override
  bool updateShouldNotify(QOnSky old) => false;
}
