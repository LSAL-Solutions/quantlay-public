import '../../widgets/team_crest.dart';

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../../layout/compact_layout.dart' show QCompact;
import '../../layout/page_format.dart' show QPageFrame;
import '../../model/team_media.dart';
import '../../model/game_clock.dart';
import '../../theme.dart';
import '../../widgets/network_mark.dart' show NetworkMark, gameNetworks;
import '../../widgets/pigment_game_card.dart' show GameCardPigment;
import '../../widgets/quantlay_carousel.dart' show QLivePip;
import '../../widgets/scene_sky.dart';
import '../../widgets/scene_text.dart';
import '../../widgets/sticky_header.dart' show QInfoScope;
import '../../widgets/arrival_reveal.dart';
import '../../widgets/scene_motion.dart';
import '../venue/weather_motion.dart';
import '../venue/weather_seam.dart';
import '../venue/weather_stage_axis.dart';
import '../walkthrough/reading_guide.dart';
import '../venue/weather_scene_size.dart';
import '../explorer/explorer_bundle.dart';
import '../venue/game_conditions.dart';
import '../venue/game_horizon.dart';
import '../venue/scene_caption.dart';
import '../venue/scene_ramp.dart';
import 'featured_weather_player.dart';
import 'featured_weather_stages.dart';
import 'week_games.dart';
import '../live/espn_game_sheet.dart' show EspnGameSheetBuilder, EspnLeader;
import '../live/live_feed.dart' show QuantlayLiveScope;
import '../live/live_field.dart';
import '../live/live_game.dart'
    show LiveGameState, LivePhase, downWords, livePeriodWords, possessionTeam;

/// Compact venue details sit between the teams when they fit; narrow layouts
/// name the place on the horizon. Conditions clear its deepest trough.
/// Scene paint never extends into the probability bar or the outcome chart.
class FeaturedGameHeader extends StatelessWidget {
  const FeaturedGameHeader({
    super.key,
    required this.bundle,
    required this.weather,
    required this.inset,
    required this.compact,
    required this.compactDesktop,
    this.playback,
    this.pageGround,
    this.layout,
  });
  final GameIdentity bundle;
  final GameHorizon weather;
  final double inset;
  final bool compact, compactDesktop;

  final FeaturedWeatherFrame? playback;
  final Color? pageGround;
  final WeatherSceneLayout? layout;

  @override
  Widget build(BuildContext context) => playback == null
      ? FeaturedWeatherPlayer(
          bundle: bundle,
          weather: weather,
          builder: (context, frame, _) => buildFrame(context, frame),
        )
      : buildFrame(context, playback!);

  Widget buildFrame(BuildContext context, FeaturedWeatherFrame playback) {
    return LayoutBuilder(
      builder: (context, bounds) {
        final scale = (MediaQuery.textScalerOf(context).scale(13) / 13).clamp(
          1.0,
          double.infinity,
        );
        return GameReaderScene(
          bundle: bundle,
          weather: weather,
          playback: playback,
          help: const ReadingHelp(topic: ReadingTopics.sky),
          layout:
              layout ??
              WeatherSceneLayout.scrolled(
                0,
                theme: weather.skyless
                    ? context.qlHeroHeader
                          .resolved(bounds.maxWidth, scale)
                          .forDome()
                    : context.qlHeroHeader.resolved(bounds.maxWidth, scale),
              ),
        );
      },
    );
  }
}

/// "Live: the scene crossfades as weather arrives" (6b). When a fresh reading
/// changes the conditions the sky shows, the old sky fades into the new one
/// over 1.6 seconds, and that is the only motion. A reading that keeps the
/// same conditions changes nothing; a first reading arrives as it always
/// has; reduced motion cuts straight to the new sky. Key it by game, so a
/// different game is never faded from this one.
class SkyCrossfade extends StatefulWidget {
  const SkyCrossfade({super.key, required this.signature, required this.child});

  /// What the sky shows, as conditions: null until a reading is bound.
  final Object? signature;
  final Widget child;
  static const duration = Duration(milliseconds: 1600);

  /// The conditions [weather] paints, kickoff and every game-time stage:
  /// temperature and wind changes inside the same skies are silent.
  static Object? of(GameHorizon weather) => weather.reading == null
      ? null
      : [
          weather.scene,
          weather.sky,
          weather.night,
          for (final period in weather.periods) ...[
            period.scene,
            period.sky,
            period.night,
          ],
        ].join('|');

  @override
  State<SkyCrossfade> createState() => _SkyCrossfadeState();
}

class _SkyCrossfadeState extends State<SkyCrossfade>
    with SingleTickerProviderStateMixin {
  Widget? from;
  late final fade =
      AnimationController(
        vsync: this,
        duration: SkyCrossfade.duration,
        value: 1,
      )..addStatusListener((status) {
        if (status == AnimationStatus.completed && from != null) {
          setState(() => from = null);
        }
      });
  late final curve = CurvedAnimation(
    parent: fade,
    curve: const Cubic(.4, 0, .2, 1),
  );

  @override
  void didUpdateWidget(covariant SkyCrossfade oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed =
        oldWidget.signature != null &&
        widget.signature != null &&
        oldWidget.signature != widget.signature;
    if (!changed) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      from = null;
      fade.value = 1;
      return;
    }
    // A change mid-fade starts from what was arriving.
    from = oldWidget.child;
    fade.forward(from: 0);
  }

  @override
  void dispose() {
    curve.dispose();
    fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.passthrough,
    children: [
      if (from case final Widget sky)
        KeyedSubtree(key: const ValueKey('sky-crossfade-from'), child: sky),
      KeyedSubtree(
        key: const ValueKey('sky-crossfade-to'),
        child: FadeTransition(
          opacity: from == null ? kAlwaysCompleteAnimation : curve,
          child: widget.child,
        ),
      ),
    ],
  );
}

/// One line's width as the scene sets it: the clean sky behind a scene's
/// centred words is measured from the words themselves.
double _lineWidth(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

int _sceneSeed(String identity) => identity.codeUnits.fold(
  2166136261,
  (hash, value) => ((hash ^ value) * 16777619) & 0x7fffffff,
);

bool _teamNameFits(
  BuildContext context,
  String name,
  double width, {
  TextStyle? style,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: name,
      style: DefaultTextStyle.of(context).style
          .merge(style ?? context.qlType.bodyLarge),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
    locale: Localizations.maybeLocaleOf(context),
    maxLines: 1,
  )..layout(maxWidth: math.max(0, width));
  final fits = !painter.didExceedMaxLines;
  painter.dispose();
  return fits;
}

/// The conditions line as a scene prints it: one sentence at one quiet
/// weight, the transition alone in colour. Held to a line limit it takes
/// the first of the line's forms that fits its room, so the quietest words
/// leave first and the answer last; without a limit it wraps whole.
class _ConditionsText extends StatelessWidget {
  const _ConditionsText(
    this.line, {
    required this.textKey,
    required this.style,
    required this.grounds,
    this.maxLines,
    this.textAlign,
    this.opacity = 1,
  });
  final ConditionsLine line;
  final Key textKey;

  /// The line's style, carrying its quiet ink.
  final TextStyle style;

  /// What the loud phrase is drawn over, sampled across its run.
  final List<Color> grounds;
  final int? maxLines;
  final TextAlign? textAlign;

  /// The quiet ink's fade, which the loud phrase follows.
  final double opacity;

  /// The one loud phrase takes the site's accent, the state you are in,
  /// stepped along its own lightness until it reads on every ground it
  /// crosses: loud never costs the line its contrast.
  static Color loudInk(BuildContext context, List<Color> grounds) {
    final accent = QuantlayRegisterTheme.of(context).accent;
    bool reads(Color ink) =>
        grounds.every((ground) => HorizonPalette._contrast(ink, ground) >= 4.5);
    if (reads(accent)) return accent;
    final hsl = HSLColor.fromColor(accent);
    final darker = SceneText.carrierInk(grounds.first).computeLuminance() < .5;
    for (var i = 1; i <= 100; i++) {
      final candidate = hsl
          .withLightness(
            (hsl.lightness + (darker ? -i : i) / 100).clamp(0.0, 1.0),
          )
          .toColor();
      if (reads(candidate)) return candidate;
    }
    return SceneText.carrierInk(grounds.first);
  }

  @override
  Widget build(BuildContext context) {
    final loud = line.transition == null
        ? null
        : loudInk(context, grounds).withValues(alpha: opacity.clamp(0.0, 1.0));
    Widget text(List<ConditionsSpan> spans) => Text.rich(
      TextSpan(
        children: [
          for (final span in spans)
            TextSpan(
              text: span.text,
              style: span.loud ? TextStyle(color: loud) : null,
            ),
        ],
      ),
      key: textKey,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
      style: style,
    );
    if (maxLines == null) return text(line.form(ConditionsSpan.lead));
    return LayoutBuilder(
      builder: (context, bounds) {
        final forms = line.forms;
        for (final form in forms) {
          final painter = TextPainter(
            text: TextSpan(
              text: form.map((span) => span.text).join(),
              style: DefaultTextStyle.of(context).style.merge(style),
            ),
            textDirection: Directionality.of(context),
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: maxLines,
          )..layout(maxWidth: bounds.maxWidth);
          final fits = !painter.didExceedMaxLines;
          painter.dispose();
          if (fits) return text(form);
        }
        return text(forms.last);
      },
    );
  }
}

@immutable
class HorizonPalette {
  const HorizonPalette(
    this.sky,
    this.ground,
    this.ink, {
    this.marks,
    this.dim = false,
    this.lifted = false,
    this.horizon,
    this.middle,
    this.middleStop = .5,
    this.dark = false,
  });
  HorizonPalette withGround(Color ground) => HorizonPalette(
    sky,
    ground,
    ink,
    marks: marks,
    dim: dim,
    lifted: lifted,
    horizon: horizon,
    middle: middle,
    middleStop: middleStop,
    dark: dark,
  );

  final Color? marks;
  final bool dim, lifted;

  /// Whether the scene is drawn for the dark theme: its marks take the
  /// board's dark-theme colours.
  final bool dark;
  final Color? horizon;
  Color get bandEnd => horizon ?? ground;

  /// The ramp's middle and where it sits (0 the top, 1 the horizon): the
  /// board's skies are three-stop gradients.
  final Color? middle;
  final double middleStop;
  Color get middleColor => middle ?? Color.lerp(sky, bandEnd, .5)!;
  List<Color> get ramp => [sky, middleColor, bandEnd];
  List<double> get rampStops => [0, middleStop, 1];

  /// The sky arriving out of the neutral band: [skyT] of the way for the sky
  /// and its horizon, [driftT] for the card beneath it.
  HorizonPalette arriving(
    Color neutral, {
    required double skyT,
    required double driftT,
  }) {
    final top = Color.lerp(neutral, sky, skyT)!;
    return HorizonPalette(
      top,
      Color.lerp(neutral, ground, driftT)!,
      SceneText.carrierInk(top),
      marks: marks,
      dim: dim,
      lifted: lifted,
      horizon: Color.lerp(neutral, bandEnd, skyT),
      middle: Color.lerp(neutral, middleColor, skyT),
      middleStop: middleStop,
      dark: dark,
    );
  }

  static HorizonPalette mix(HorizonPalette a, HorizonPalette b, double t) {
    final sky = Color.lerp(a.sky, b.sky, t)!;
    return HorizonPalette(
      sky,
      Color.lerp(a.ground, b.ground, t)!,
      SceneText.carrierInk(sky),
      marks: Color.lerp(a.marks ?? a.ink, b.marks ?? b.ink, t),
      dim: b.dim,
      lifted: b.lifted,
      horizon: Color.lerp(a.bandEnd, b.bandEnd, t),
      middle: Color.lerp(a.middleColor, b.middleColor, t),
      middleStop: a.middleStop + (b.middleStop - a.middleStop) * t,
      dark: b.dark,
    );
  }

  /// Any forecast crossing into night uses its own cool night hue to keep
  /// preceding daylight atmospheric. Day-only and indoor scenes are unchanged.
  factory HorizonPalette.stage(
    BuildContext context,
    GameHorizon weather,
    GameHorizon forecast,
  ) {
    final base = HorizonPalette.of(context, weather);
    final night = forecast.periods
        .where(
          (p) =>
              p.night &&
              (weather.period == null ||
                  p.start.isAfter(weather.period!.start)),
        )
        .firstOrNull;
    if (weather.night || weather.scene == HorizonScene.dome || night == null) {
      return base;
    }
    final cool = HorizonPalette.of(context, forecast.during(night));
    final t = context.qlHeroHeader.twilightMix;
    final sky = Color.lerp(base.sky, cool.sky, t)!;
    return HorizonPalette(
      sky,
      base.ground,
      SceneText.carrierInk(sky),
      marks: base.marks,
      dim: base.dim,
      lifted: base.lifted,
      horizon: Color.lerp(base.bandEnd, cool.bandEnd, t),
      middle: Color.lerp(base.middleColor, cool.middleColor, t),
      middleStop: base.middleStop,
      dark: base.dark,
    );
  }

  factory HorizonPalette.frame(
    BuildContext context,
    FeaturedWeatherFrame frame, {
    Color? pageGround,
  }) {
    final current = HorizonPalette.of(
      context,
      frame.current,
      pageGround: pageGround,
    );
    final dark = context.qlScheme.brightness == Brightness.dark;
    final page = pageGround ?? context.qlScheme.surface;
    final stages = [
      for (final stage in frame.timeline.stages)
        (
          HorizonPalette.of(
            context,
            frame.weather.during(stage.period),
            pageGround: page,
          ),
          stage.share,
        ),
    ];
    if (stages.length < 2) return current;

    // One blended base for the whole game. Hue follows the time-weighted sky;
    // value always comes from the actual page, never from a fixed card token.
    var x = 0.0, y = 0.0, mean = 0.0, total = 0.0;
    for (final (palette, share) in stages) {
      final sky = HSLColor.fromColor(palette.sky);
      final angle = sky.hue * math.pi / 180;
      x += math.cos(angle) * share;
      y += math.sin(angle) * share;
      mean += sky.lightness * share;
      total += share;
    }
    mean /= total;
    final hue = (math.atan2(y, x) * 180 / math.pi + 360) % 360;
    final base = cardGround(
      page: page,
      sky: HSLColor.fromColor(current.sky).withHue(hue).toColor(),
      dark: dark,
    );
    final excursion = stages
        .map((s) => (HSLColor.fromColor(s.$1.sky).lightness - mean).abs())
        .reduce(math.max);
    Color during(HorizonPalette palette) => cardGround(
      page: page,
      sky: palette.sky,
      dark: dark,
      drift: excursion < .001
          ? 0
          : (HSLColor.fromColor(palette.sky).lightness - mean) /
                excursion *
                (dark ? .025 : .015),
    );
    final previous = HorizonPalette.of(
      context,
      frame.previous,
      pageGround: page,
    );
    final ground = frame.settled
        ? base
        : Color.lerp(
            during(previous),
            frame.settling ? base : during(current),
            frame.cardMix,
          )!;
    return HorizonPalette(
      current.sky,
      ground,
      current.ink,
      marks: current.marks,
      dim: current.dim,
      lifted: current.lifted,
      horizon: current.bandEnd,
      middle: current.middle,
      middleStop: current.middleStop,
      dark: current.dark,
    );
  }

  /// The page supplies value and chroma; the sky supplies the full hue angle.
  /// These are the same normalized HSL channels used by the scene ramps.
  /// Drift is transient and cannot erase the two-point separation floor.
  static Color cardGround({
    required Color page,
    required Color sky,
    required bool dark,
    double drift = 0,
  }) {
    final ground = HSLColor.fromColor(page);
    final limit = dark ? .025 : .015;
    final delta = math.max(
      .02,
      (dark ? .04 : .025) + drift.clamp(-limit, limit),
    );
    return HSLColor.fromAHSL(
      1,
      HSLColor.fromColor(sky).hue,
      (ground.saturation * .55 + (dark ? .02 : .03)).clamp(0.0, 1.0),
      (ground.lightness + delta).clamp(0.0, 1.0),
    ).toColor();
  }

  final Color sky, ground, ink;
  factory HorizonPalette.of(
    BuildContext context,
    GameHorizon weather, {
    Color? pageGround,
  }) {
    final scene = weather.scene == HorizonScene.wind
        ? weather.night
              ? HorizonScene.night
              : weather.sky == HorizonScene.overcast
              ? HorizonScene.overcast
              : HorizonScene.wind
        : weather.scene;
    final dark = context.qlScheme.brightness == Brightness.dark;
    final page = pageGround ?? context.qlScheme.surface;
    final night =
        scene != HorizonScene.dome &&
        (weather.night || scene == HorizonScene.night);
    final dim = dark && !night && scene != HorizonScene.dome;
    final lifted = !dark && night;
    final board = SceneRamp.of(scene, dark: dark);
    if (board == null) return _neutral(context, page, dark: dark);
    // The board's six skies, as drawn: the dark theme's sit on carbon and
    // the light theme's on bone, so neither retunes the page. Weather after
    // dark keeps its own marks over the night sky.
    final ramp = night && scene != HorizonScene.night
        ? board.toward(SceneRamp.of(HorizonScene.night, dark: dark)!, .8)
        : board;
    final ink = SceneText.carrierInk(ramp.top);
    return HorizonPalette(
      ramp.top,
      cardGround(page: page, sky: ramp.top, dark: dark),
      ink,
      // Thin marks (streaks, haze, the roof's ribs) in the scene's quiet ink.
      marks: ink.computeLuminance() > .5
          ? const Color(0xffc8c5d0)
          : scene == HorizonScene.dome
          ? const Color(0xff827567)
          : const Color(0xff25434a),
      dim: dim,
      lifted: lifted,
      horizon: ramp.bottom,
      middle: ramp.middleColor,
      middleStop: ramp.stop,
      dark: dark,
    );
  }

  /// No bound reading: a quiet band in the page's own ladder, never a sky.
  static HorizonPalette _neutral(
    BuildContext context,
    Color page, {
    required bool dark,
  }) {
    const top = Color(0xffd0cdc6), landing = Color(0xffe6e2da);
    // In the dark theme the band is context, so it sits a step below the page
    // it introduces, never above it: one step (the page to its cards) under
    // the ground at the top, half a step at the horizon.
    final scheme = context.qlScheme;
    final ground = HSLColor.fromColor(page).lightness;
    final step =
        (HSLColor.fromColor(QuantlayColors.paperOf(scheme)).lightness -
                HSLColor.fromColor(scheme.surface).lightness)
            .abs()
            .clamp(.01, .06);
    Color bounded(Color color, {bool horizon = false}) {
      final hsl = HSLColor.fromColor(color);
      if (dark) {
        return hsl
            .withLightness((ground - (horizon ? step / 2 : step)).clamp(0, 1))
            .toColor();
      }
      return hsl.withLightness(hsl.lightness.clamp(.55, .88)).toColor();
    }

    final layers = QuantlayVisualLayers.of(context);
    final sky = layers.scene(bounded(top)),
        bandEnd = layers.scene(bounded(landing, horizon: true));
    return HorizonPalette(
      sky,
      cardGround(page: page, sky: sky, dark: dark),
      SceneText.carrierInk(sky),
      marks: dark ? const Color(0xffb9bbb7) : null,
      dim: dark,
      horizon: bandEnd,
      dark: dark,
    );
  }

  /// The card follows the actual page ground, faintly tinted by the sky.
  /// The band owns its ramp; body copy always sits on this flat surface.
  ThemeData cardTheme(BuildContext context, {Color? pageGround}) {
    final ink = SceneText.carrierInk(ground);
    final dark = ink.computeLuminance() > .5;
    final base = dark ? QuantlayColors.dark : QuantlayColors.light;
    final direction = dark ? 1 : -1;
    Color step(double amount) {
      final hsl = HSLColor.fromColor(ground);
      return hsl
          .withLightness((hsl.lightness + direction * amount).clamp(0.0, 1.0))
          .toColor();
    }

    Color measured(Color color, double minimum) {
      if (_contrast(color, ground) >= minimum) return color;
      final hsl = HSLColor.fromColor(color);
      for (var i = 1; i <= 100; i++) {
        final candidate = hsl
            .withLightness(
              (hsl.lightness + (dark ? 1 : -1) * i / 100).clamp(0.0, 1.0),
            )
            .toColor();
        if (_contrast(candidate, ground) >= minimum) return candidate;
      }
      return ink;
    }

    final quiet = measured(Color.lerp(ground, ink, .82)!, 4.5);
    final rule = Color.lerp(ground, ink, .26)!;
    final scheme = base.copyWith(
      surface: ground,
      surfaceContainerLowest: ground,
      surfaceContainerLow: ground,
      surfaceContainer: step(.035),
      surfaceContainerHigh: step(.055),
      surfaceContainerHighest: step(.075),
      onSurface: ink,
      onSurfaceVariant: quiet,
      primary: measured(base.primary, 3),
      onPrimary: base.onPrimary,
      primaryContainer: step(.035),
      onPrimaryContainer: ink,
      secondary: quiet,
      onSecondary: ground,
      secondaryContainer: step(.035),
      onSecondaryContainer: ink,
      tertiary: quiet,
      onTertiary: ground,
      tertiaryContainer: step(.035),
      onTertiaryContainer: ink,
      outline: quiet,
      outlineVariant: rule,
      inverseSurface: ink,
      onInverseSurface: ground,
    );
    final type = context.qlType.copyWith(
      styles: {
        for (final entry in context.qlType.styles.entries)
          entry.key: entry.value.copyWith(
            color: [QTypeRole.caption, QTypeRole.kicker].contains(entry.key)
                ? quiet
                : ink,
          ),
      },
    );
    final theme = QuantlayTheme.build(
      scheme,
      type: type,
      actions: context.qlActions,
      heroHeader: context.qlHeroHeader,
    );
    final chart = theme.extension<QuantlayChartTheme>()!.copyWith(
      paper: ground,
      frame: ground,
      rule: rule,
      context: quiet.withValues(alpha: dark ? .22 : .28),
      answer: ink,
      pinned: ink,
    );
    return theme.copyWith(
      extensions: [
        ...theme.extensions.values.where((e) => e is! QuantlayChartTheme),
        chart,
      ],
    );
  }

  static double _contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return (math.max(x, y) + .05) / (math.min(x, y) + .05);
  }
}

class _SkyPainter extends CustomPainter {
  _SkyPainter(
    this.weather,
    this.palette, {
    required this.seed,
    required this.settled,
    this.bands = const [],
    this.clock,
    this.mobile = false,
    this.seam,
    this.marksOpacity = 1,
    this.stripMix = 0,
    this.transitionWidth = .08,
    this.clearLeft = 0,
    this.clearZone,
    this.marksFloor = .76,
    this.lightsAt,
    this.falling = false,
    this.topEdge = true,
  }) : super(repaint: clock);

  /// Only what falls (rain, snow) and nothing of the sky: weather laid over
  /// what stands under it, a game in play's field.
  final bool falling;

  /// The fine line along the sky's top, where a card's scene meets what is
  /// above it; a scene whose sky runs on up behind the chrome has none.
  final bool topEdge;
  final ValueListenable<double>? clock;
  final double marksOpacity, stripMix, transitionWidth;
  final bool mobile;
  final WeatherSeam? seam;
  final GameHorizon weather;
  final HorizonPalette palette;
  final int seed;

  /// Text sits on clean sky: the weather that falls or drifts is masked out
  /// of this many pixels at the scene's start, feathered over the next 80.
  /// The sun, moon, stars and roof are never masked.
  final double clearLeft;

  /// The same, for the block of words a layout prints over its sky (the
  /// venue and kickoff in the middle), with a soft 24-pixel edge.
  final Rect? clearZone;

  /// How far down the scene its marks reach; a card below covers the rest.
  final double marksFloor;

  /// Where the sun or moon sits, as fractions of the scene. By default the
  /// board's place: high at the right, and low at dusk in the dark theme. A
  /// layout whose identity holds that corner gives the lights clear sky.
  final Offset? lightsAt;

  /// The settled band keeps every chronological stage at its real time share.
  final bool settled;
  final List<(GameHorizon, HorizonPalette, double)> bands;

  @override
  void paint(Canvas canvas, Size size) {
    if (falling) {
      atmosphere(canvas, size, weather, palette);
      return;
    }
    paintSky(canvas, size);
    final horizon = seam;
    if (horizon == null) return;
    // The scrim follows this same path. It never draws a rectangular shelf.
    canvas.save();
    canvas.clipPath(horizon.skyClip(size));
    final scrim = palette.ink.computeLuminance() > .5
        ? Colors.black
        : Colors.white;
    for (var i = 6; i > 0; i--) {
      canvas.drawPath(
        horizon.cardFill(size, rise: i * 2),
        Paint()..color = scrim.withValues(alpha: .008),
      );
    }
    canvas.restore();
    canvas.drawPath(horizon.cardFill(size), Paint()..color = palette.ground);
    canvas.drawPath(
      horizon.edge(size),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = SceneText.carrierInk(palette.ground).withValues(alpha: .13),
    );
  }

  void paintSky(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    Color strip(Color colour, HorizonPalette of) =>
        Color.lerp(colour, Color.lerp(of.sky, of.bandEnd, .5)!, stripMix)!;
    void sky(HorizonPalette of, Rect region) {
      canvas.drawRect(
        region,
        Paint()
          ..isAntiAlias = false
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [for (final colour in of.ramp) strip(colour, of)],
            stops: of.rampStops,
          ).createShader(rect),
      );
      // This edge shares the stage's geometry and clock; it cannot trail the sky.
      if (topEdge) {
        canvas.drawLine(
          Offset(region.left, .5),
          Offset(region.right, .5),
          Paint()
            ..strokeWidth = 1
            ..color = (of.marks ?? of.ink).withValues(alpha: .24),
        );
      }
    }

    void marks(GameHorizon weather, HorizonPalette palette, [int salt = 0]) {
      if (marksOpacity <= 0) return;
      if (marksOpacity < 1) {
        canvas.saveLayer(
          rect,
          Paint()..color = Colors.white.withValues(alpha: marksOpacity),
        );
      }
      atmosphere(canvas, size, weather, palette, salt: salt);
      if (marksOpacity < 1) canvas.restore();
    }

    if (bands.isEmpty || bands.length == 1) {
      final band = bands.isEmpty ? (weather, palette, 1.0) : bands.single;
      sky(band.$2, rect);
      marks(band.$1, band.$2);
      return;
    }

    final axis = WeatherStageAxis(
      bands.map((b) => b.$3).toList(),
      transitionWidth: transitionWidth,
    );
    final palettes = bands.map((b) => b.$2).toList();
    // Two strips share each sample's middle row, so the board's three-stop
    // skies blend across the stage boundaries as they do within a stage.
    final upper = <Offset>[], lower = <Offset>[];
    final upperColours = <Color>[], lowerColours = <Color>[];
    for (final x in axis.samples) {
      final colour = axis.sample(x, palettes, HorizonPalette.mix);
      final middle = colour.middleStop * size.height;
      upper.addAll([Offset(x * size.width, 0), Offset(x * size.width, middle)]);
      lower.addAll([
        Offset(x * size.width, middle),
        Offset(x * size.width, size.height),
      ]);
      upperColours.addAll([
        strip(colour.sky, colour),
        strip(colour.middleColor, colour),
      ]);
      lowerColours.addAll([
        strip(colour.middleColor, colour),
        strip(colour.bandEnd, colour),
      ]);
    }
    for (final (vertices, colours) in [
      (upper, upperColours),
      (lower, lowerColours),
    ]) {
      final mesh = ui.Vertices(
        ui.VertexMode.triangleStrip,
        vertices,
        colors: colours,
      );
      canvas.drawVertices(mesh, BlendMode.src, Paint());
      mesh.dispose();
    }
    var start = 0.0;
    for (var i = 0; i < bands.length; i++) {
      final band = bands[i];
      final end = axis.boundaries[i + 1];
      final before = i == 0 ? 0.0 : axis.halfTransition(i);
      final after = i == bands.length - 1 ? 0.0 : axis.halfTransition(i + 1);
      canvas.saveLayer(rect, Paint());
      // Each stage its own clouds and streaks (owner 2026-10-21: "crease
      // lines on movement"): the same marks under two masks thinned to a
      // still stripe that the weather drifted through.
      marks(band.$1, band.$2, i * 7919);
      // Its marks hand over to the next stage's on the sky's own smoothstep.
      final (colours, stops) = _handOver(
        start - before,
        start + before,
        end - after,
        end + after,
        opensIn: i > 0,
        closesOut: i < bands.length - 1,
      );
      canvas.drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = LinearGradient(
            colors: colours,
            stops: stops,
          ).createShader(rect),
      );
      canvas.restore();
      start = end;
    }
  }

  /// A mask that keeps a stage's marks from [a]..[b] to [c]..[d], easing in
  /// and out on a smoothstep rather than a straight ramp, so no edge shows
  /// where one stage's weather gives way to the next's.
  static (List<Color>, List<double>) _handOver(
    double a,
    double b,
    double c,
    double d, {
    required bool opensIn,
    required bool closesOut,
  }) {
    const steps = [0.0, .25, .5, .75, 1.0];
    double ease(double t) => t * t * (3 - 2 * t);
    final colours = <Color>[], stops = <double>[];
    for (final t in steps) {
      colours.add(Colors.white.withValues(alpha: opensIn ? ease(t) : 1));
      stops.add((a + (b - a) * t).clamp(0.0, 1.0));
    }
    for (final t in steps) {
      colours.add(Colors.white.withValues(alpha: closesOut ? ease(1 - t) : 1));
      stops.add((c + (d - c) * t).clamp(0.0, 1.0));
    }
    return (colours, stops);
  }

  /// The scene board's marks ("Weather scenes: dark mode + every condition",
  /// 5b), with its motion rules (6c, as the owner moved them on 2026-10-21):
  /// the weather drifts and falls, the lights live, text sits on clean sky.
  /// Every mark reads the recorded weather; nothing is decoration.
  void atmosphere(
    Canvas canvas,
    Size size,
    GameHorizon weather,
    HorizonPalette palette, {
    int salt = 0,
  }) {
    final lightsAt = this.lightsAt;
    final w = size.width, h = size.height;
    final scene = weather.scene, dark = palette.dark;
    final mark = palette.marks ?? palette.ink;
    final motion = WeatherMotion(weather);
    final seconds = clock?.value ?? 0.0;
    final random = math.Random(seed + salt);
    double phase(double period, double offset, bool moving) =>
        ((moving ? seconds / period : 0) + offset) % 1;
    // The marks thin out above the floor rather than stop at a hard line.
    canvas.saveLayer(Offset.zero & size, Paint());

    // The lights: still, and never masked.
    if (scene == HorizonScene.dome && !falling) {
      _structure(canvas, size, () => _roof(canvas, size, dark));
    }
    final living = motion.lightsMove ? seconds : 0.0;
    if (motion.sunny && !falling) _sun(canvas, size, dark, lightsAt, living);
    if (scene == HorizonScene.night && !falling) {
      _stars(canvas, size, motion.twinkles ? living : 0, seed + salt);
      _moon(canvas, size, lightsAt, living);
    }
    if (scene != HorizonScene.dome &&
        !falling &&
        (weather.night || scene == HorizonScene.night)) {
      _stadiumLights(canvas, size);
    }

    // The weather: one layer moves, and none of it crosses the text's sky.
    final masked = clearLeft > 0 || clearZone != null;
    if (masked) canvas.saveLayer(Offset.zero & size, Paint());
    final cloudy =
        motion.cloudy &&
        scene != HorizonScene.fog &&
        scene != HorizonScene.snow;
    if ((cloudy || motion.faintClouds) && !falling) {
      _clouds(
        canvas,
        size,
        seed: seed + salt,
        faint: !cloudy,
        overcast: (weather.sky ?? scene) != HorizonScene.clear && cloudy,
        dark: dark,
        cover: motion.number('cloudCover'),
        drift: motion.cloudsMove ? seconds / motion.cloudPeriod : 0,
        direction: motion.direction < 0 ? -1 : 1,
      );
    }
    if (scene == HorizonScene.rain) {
      // Streaks lean with the recorded wind; with none they keep the board's
      // gentle slant. The fall follows the band; streaks fall at depth, each
      // in its own place, never in columns (owner 2026-10-21).
      final slant =
          (motion.direction == 0 ? -1.0 : motion.direction.sign) *
          (.12 + .3 * motion.windFraction);
      final length = (h * .34).clamp(14.0, 40.0);
      final speed = motion.precipitationMoves ? 96 / motion.rainPeriod : 0.0;
      // Over a field the streaks catch the stadium's light.
      final colour = falling
          ? const Color(0x59f3efe6)
          : dark
          ? const Color(0x429bd4cf)
          : const Color(0x3825434a);
      final density = 22 / motion.rainSpacing;
      final reach = (slant * (h + length)).abs();
      final rain = math.Random(seed + salt + 17);
      for (final (count, long, alpha, pace, width) in [
        ((w / 9 * density).round(), .55, .55, .75, .7),
        ((w / 16 * density).round(), 1.0, 1.0, 1.25, 1.0),
      ]) {
        final paint = Paint()
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round;
        final streak = length * long;
        final span = h + streak;
        for (var i = 0; i < count; i++) {
          final x0 = rain.nextDouble() * (w + reach * 2) - reach;
          final y = (rain.nextDouble() * span + seconds * speed * pace) % span - streak;
          final x = x0 + slant * y;
          paint.color = colour.withValues(
            alpha: colour.a * alpha * (.6 + .4 * rain.nextDouble()),
          );
          canvas.drawLine(
            Offset(x, y),
            Offset(x + slant * streak, y + streak),
            paint,
          );
        }
      }
    }
    if (scene == HorizonScene.snow) {
      // Flakes at two depths, each falling and swaying on its own (owner
      // 2026-10-21: no lattice); gusts push them sideways.
      final t = motion.precipitationMoves ? seconds : 0.0;
      final push = motion.direction * (motion.gust / 35).clamp(0.0, 1.5) * 40;
      final fall = 96 / motion.snowPeriod;
      final snow = math.Random(seed + salt + 29);
      final density = 1 / (motion.snowCell * motion.snowCell);
      for (final (count, radius, colour, pace, drift) in [
        (
          (w / 14 * density).round(),
          1.0,
          dark ? const Color(0x99eee8de) : const Color(0xbfffffff),
          .7,
          -14.0,
        ),
        (
          (w / 26 * density).round(),
          1.6,
          dark ? const Color(0xffeee8de) : const Color(0xffffffff),
          1.1,
          20.0,
        ),
      ]) {
        final paint = Paint()..color = colour;
        final span = h + 8;
        for (var i = 0; i < count; i++) {
          final x0 = snow.nextDouble() * w;
          final y0 = snow.nextDouble() * span;
          final sway = 3 + 5 * snow.nextDouble(), beat = 2.5 + 3 * snow.nextDouble();
          final phase0 = snow.nextDouble() * math.pi * 2;
          final size = radius * (.7 + .6 * snow.nextDouble());
          final y = (y0 + t * fall * pace) % span - 4;
          final x =
              (x0 + t * (drift + push) / motion.snowPeriod * pace + sway * math.sin(t / beat + phase0)) %
                  (w + 8) -
              4;
          canvas.drawCircle(Offset(x, y), size, paint);
        }
      }
    }
    if (scene == HorizonScene.fog && !falling) {
      // Fog lies in soft banks that drift, not bars.
      _fog(
        canvas,
        size,
        seed: seed + salt,
        colour: Color.lerp(palette.bandEnd, mark, .3)!,
        drift: seconds / motion.cloudPeriod,
        direction: motion.direction < 0 ? -1 : 1,
      );
    }
    if (scene == HorizonScene.wind && !falling) {
      for (var i = 0; i < 3; i++) {
        final p = phase(motion.windPeriod, random.nextDouble(), motion.windMoves);
        final y = h * (.24 + i * .16 + random.nextDouble() * .03);
        final direction = motion.direction == 0 ? 1.0 : motion.direction.sign;
        final dx = (p - .5) * w * .24 * direction;
        // Enter and leave the loop at zero opacity; the streak never jumps
        // back across the scene at its repeat boundary, and it fades at
        // both its ends rather than stopping on a cut.
        final envelope = seconds == 0 ? .8 : math.pow(math.sin(p * math.pi), 2);
        final alpha = envelope * (dark ? .45 : .3);
        final from = w * .025, to = w * (.66 + motion.windFraction * .30);
        canvas.save();
        canvas.translate(dx, 0);
        canvas.drawPath(
          Path()
            ..moveTo(from, y)
            ..cubicTo(w * .35, y - 6, w * .63, y + 6, to, y - 5),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = .9
            ..shader = LinearGradient(
              colors: [
                mark.withValues(alpha: 0),
                mark.withValues(alpha: alpha),
                mark.withValues(alpha: alpha),
                mark.withValues(alpha: 0),
              ],
              stops: const [0, .25, .7, 1],
            ).createShader(Rect.fromLTRB(from, y - 8, to, y + 8)),
        );
        canvas.restore();
      }
    }
    if (motion.haze && scene != HorizonScene.wind && !falling) {
      final shift =
          math.sin(
            phase(motion.hazePeriod, .37, motion.hazeMoves) * math.pi * 2,
          ) *
          1.5;
      // Heat shimmers as a soft band low in the sky, not a line.
      final band = Rect.fromLTRB(0, h * .6 + shift, w, h * .78 + shift);
      final tint = mark.withValues(alpha: dark ? .12 : .05);
      canvas.drawRect(
        band,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [tint.withValues(alpha: 0), tint, tint.withValues(alpha: 0)],
          ).createShader(band),
      );
    }
    if (masked) {
      void keep(List<Color> colours, List<double> stops) => canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = LinearGradient(
            colors: colours,
            stops: [for (final stop in stops) stop.clamp(0.0, 1.0)],
          ).createShader(Offset.zero & size),
      );
      const clear = Colors.transparent, kept = Colors.white;
      if (clearLeft > 0) {
        // The words' sky clears on a smoothstep over 120 pixels, so drifting
        // weather fades as it nears them rather than meeting a straight edge.
        const ease = [0.0, .16, .5, .84, 1.0];
        keep(
          [clear, for (final a in ease) kept.withValues(alpha: a), kept],
          [
            0,
            for (var i = 0; i < ease.length; i++) (clearLeft + 120 * i / (ease.length - 1)) / w,
            1,
          ],
        );
      }
      if (clearZone case final Rect zone) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(zone, const Radius.circular(24)),
          Paint()
            ..blendMode = BlendMode.dstOut
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
        );
      }
      canvas.restore();
    }
    // A roof no source has called open or closed: its frame stands round
    // the weather outside, the crown open to the sky.
    if (weather.roofUnconfirmed && !falling) {
      _structure(
        canvas,
        size,
        () => _ribs(
          canvas,
          size,
          arcs: mark.withValues(alpha: dark ? .2 : .16),
          seams: mark.withValues(alpha: dark ? .12 : .1),
        ),
        open: true,
      );
    }
    if (marksFloor < 1) {
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: const [Colors.white, Colors.white, Colors.transparent],
            stops: [0, (marksFloor - .14).clamp(0.0, 1.0), marksFloor],
          ).createShader(Offset.zero & size),
      );
    }
    canvas.restore();
  }

  /// The scene's clouds (owner 2026-10-21: "the clouds are just like blurs
  /// … not convincing"): cumulus with a shape, lit above and shaded beneath,
  /// at two depths that drift at their own pace, the near over the far; an
  /// overcast sky also carries a soft deck along its top. How many follows
  /// the recorded cover; a clear day keeps two small ones, far off.
  static void _clouds(
    Canvas canvas,
    Size size, {
    required int seed,
    required bool faint,
    required bool overcast,
    required bool dark,
    required double? cover,
    required double drift,
    required int direction,
  }) {
    final w = size.width, h = size.height;
    final (lit, shade) = dark
        ? (const Color(0xff9aa4a8), const Color(0xff4a5357))
        : overcast
        ? (const Color(0xffeceae4), const Color(0xffa29d95))
        : (const Color(0xfffcf9f3), const Color(0xffcfc8bc));
    final amount = ((cover ?? (faint ? 15 : 70)) / 100).clamp(0.0, 1.0);
    final rng = math.Random(seed ^ 0x6c0d);
    final base = (h * 1.1).clamp(90.0, w * .85);
    void layer(int count, double scale, double alpha, double top, double depth, double pace) {
      for (var i = 0; i < count; i++) {
        final width = base * scale * (.85 + .3 * rng.nextDouble());
        final art = _CloudArt.of(
          seed: seed * 31 + i * 7 + (scale * 100).round(),
          width: width,
          lit: lit,
          shade: shade,
        );
        final span = w + width;
        final start = (i + rng.nextDouble() * .6) / count;
        var x = ((start + drift * pace) % 1) * span - width;
        if (direction < 0) x = w - x - width;
        final y = h * (top + depth * rng.nextDouble()) - art.height / 2;
        art.paint(canvas, Offset(x, y), alpha);
      }
    }

    if (overcast) {
      // The deck: a long soft bank along the top of the sky.
      final deck = _CloudArt.of(seed: seed, width: w * 1.5, lit: lit, shade: shade, deck: true);
      final x = -((drift * .4) % 1) * w * .5 * direction - w * .25;
      deck.paint(canvas, Offset(x, -deck.height * .38), dark ? .45 : .6);
    }
    if (faint) {
      layer(2, .42, dark ? .4 : .75, .14, .22, .6);
      return;
    }
    layer(2 + (amount * 2).round(), .55, dark ? .38 : .55, .06, .2, .6);
    layer(1 + (amount * 2).round(), .82, dark ? .62 : .9, .22, .22, 1);
  }

  /// Fog in soft banks across the scene, drifting slowly (owner 2026-10-21:
  /// no hard bars).
  static void _fog(
    Canvas canvas,
    Size size, {
    required int seed,
    required Color colour,
    required double drift,
    required int direction,
  }) {
    final w = size.width, h = size.height;
    for (var i = 0; i < 3; i++) {
      final bank = _CloudArt.of(
        seed: seed + i * 13,
        width: w * 1.6,
        lit: colour,
        shade: colour,
        deck: true,
      );
      final x = -(((drift * (.5 + .25 * i)) + i * .3) % 1) * w * .6 * direction - w * .3;
      bank.paint(canvas, Offset(x, h * (.22 + i * .18) - bank.height / 2), .5);
    }
  }

  /// A radial wash from [colour] to clear at 70% of an ellipse's radii.
  static void _ellipse(
    Canvas canvas,
    Offset centre,
    double rx,
    double ry,
    Color colour, {
    double blur = 0,
  }) {
    if (rx <= 0 || ry <= 0) return;
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.scale(rx / ry, 1);
    final circle = Rect.fromCircle(center: Offset.zero, radius: ry);
    canvas.drawCircle(
      Offset.zero,
      ry,
      Paint()
        ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null
        ..shader = RadialGradient(
          colors: [colour, colour.withValues(alpha: 0)],
          stops: const [0, .7],
        ).createShader(circle),
    );
    canvas.restore();
  }

  /// The sun, its light alive (owner 2026-10-21: "movement will help"): a
  /// bloom that breathes, faint glare turning slowly through it, a soft-
  /// edged disc. In the dark theme it is low, a clay glow at dusk.
  static void _sun(Canvas canvas, Size size, bool dark, Offset? at, double seconds) {
    final w = size.width, h = size.height;
    final r = (h * .177).clamp(8.0, 18.0);
    final place = at ?? Offset(.81, dark ? .635 : .344);
    final centre = Offset(w * place.dx, h * place.dy);
    final warm = dark ? const Color(0xffd59662) : const Color(0xfff5c9a0);
    final core = dark ? const Color(0xfff5b59f) : const Color(0xfff7e6c4);
    final breathe = 1 + .05 * math.sin(seconds * 2 * math.pi / 7);
    // The bloom.
    final bloom = r * 5.2 * breathe;
    canvas.drawCircle(
      centre,
      bloom,
      Paint()
        ..shader = RadialGradient(
          colors: [
            warm.withValues(alpha: dark ? .5 : .42),
            warm.withValues(alpha: dark ? .16 : .12),
            warm.withValues(alpha: 0),
          ],
          stops: const [0, .32, 1],
        ).createShader(Rect.fromCircle(center: centre, radius: bloom)),
    );
    // Glare: long faint rays of uneven length, turning once in three minutes.
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..rotate(seconds * 2 * math.pi / 180);
    final rays = Path();
    const count = 14;
    for (var i = 0; i < count; i++) {
      final angle = i * 2 * math.pi / count + (i.isOdd ? .09 : 0);
      final reach = r * (2.6 + 1.4 * ((i * 7) % 5) / 4);
      final half = .035 + .02 * (i % 3);
      rays
        ..moveTo(math.cos(angle - half) * r * 1.05, math.sin(angle - half) * r * 1.05)
        ..lineTo(math.cos(angle) * reach, math.sin(angle) * reach)
        ..lineTo(math.cos(angle + half) * r * 1.05, math.sin(angle + half) * r * 1.05)
        ..close();
    }
    canvas
      ..drawPath(
        rays,
        Paint()
          ..shader = RadialGradient(
            colors: [core.withValues(alpha: .13), core.withValues(alpha: 0)],
            stops: const [.25, 1],
          ).createShader(Rect.fromCircle(center: Offset.zero, radius: r * 4)),
      )
      ..restore();
    // The disc, its edge soft.
    canvas
      ..drawCircle(
        centre,
        r * 1.5,
        Paint()
          ..shader = RadialGradient(
            colors: [core.withValues(alpha: .6), core.withValues(alpha: 0)],
            stops: const [.55, 1],
          ).createShader(Rect.fromCircle(center: centre, radius: r * 1.5)),
      )
      ..drawCircle(
        centre,
        r,
        Paint()
          ..shader = RadialGradient(
            colors: [Color.lerp(core, const Color(0xffffffff), .55)!, core],
          ).createShader(Rect.fromCircle(center: centre, radius: r)),
      );
  }

  /// The night's stars (owner 2026-10-21): a field of them, few bright and
  /// many faint, each twinkling on its own clock; now and then one falls.
  static void _stars(Canvas canvas, Size size, double seconds, int seed) {
    final w = size.width, h = size.height;
    final across = math.min(1.0, w / 390);
    final star = Paint();
    for (var tile = 0; tile * 390 < w; tile++) {
      final rng = math.Random(seed * 31 + tile);
      for (var i = 0; i < 28; i++) {
        final x = tile * 390 + rng.nextDouble() * 390 * across;
        final y = h * .64 * math.pow(rng.nextDouble(), 1.35);
        final bright = math.pow(rng.nextDouble(), 3).toDouble();
        final period = 2.5 + 6 * rng.nextDouble(), phase = rng.nextDouble();
        if (x > w) continue;
        final twinkle = .5 + .5 * math.sin((seconds / period + phase) * 2 * math.pi);
        final alpha = (.28 + .62 * bright) * (seconds == 0 ? .8 : .5 + .5 * twinkle);
        final radius = .55 + 1.05 * bright;
        star.color = const Color(0xffeee8de).withValues(alpha: alpha);
        canvas.drawCircle(Offset(x, y), radius, star);
        if (bright > .45) {
          final glow = Rect.fromCircle(center: Offset(x, y), radius: radius * 4);
          canvas.drawCircle(
            Offset(x, y),
            radius * 4,
            Paint()
              ..shader = RadialGradient(
                colors: [
                  const Color(0xffeee8de).withValues(alpha: alpha * .3),
                  const Color(0x00eee8de),
                ],
              ).createShader(glow),
          );
        }
      }
    }
    // A shooting star, once in a while, across the top of the sky.
    if (seconds <= 0) return;
    const every = 23.0, lasts = .9;
    final k = (seconds + seed % 11) % every;
    if (k > lasts) return;
    final t = k / lasts;
    final from = Offset(w * (.45 + .3 * ((seed ~/ 7) % 3) / 2), h * .07);
    final travel = Offset(-w * .32, h * .16);
    final head = from + travel * t;
    final tail = head - travel * .3;
    canvas.drawLine(
      tail,
      head,
      Paint()
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          colors: [
            const Color(0x00eee8de),
            const Color(0xffeee8de).withValues(alpha: math.sin(t * math.pi)),
          ],
        ).createShader(Rect.fromPoints(tail, head)),
    );
  }

  /// The moon (owner 2026-10-21): a true crescent, its dark side faintly lit
  /// by the earth and its face marked, floating a little in its halo.
  static void _moon(Canvas canvas, Size size, Offset? at, double seconds) {
    final w = size.width, h = size.height;
    final r = (h * .135).clamp(8.0, 14.0);
    final place = at ?? const Offset(.81, .32);
    final centre = Offset(w * place.dx, h * place.dy + 1.5 * math.sin(seconds * 2 * math.pi / 16));
    final halo = r * 3.4 * (1 + .05 * math.sin(seconds * 2 * math.pi / 9));
    canvas.drawCircle(
      centre,
      halo,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x389bd4cf), Color(0x0f9bd4cf), Color(0x009bd4cf)],
          stops: [0, .4, 1],
        ).createShader(Rect.fromCircle(center: centre, radius: halo)),
    );
    final face = Rect.fromCircle(center: centre, radius: r);
    final disc = Path()..addOval(face);
    final lit = Path.combine(
      PathOperation.difference,
      disc,
      Path()..addOval(Rect.fromCircle(center: centre + Offset(r * .52, -r * .3), radius: r * .94)),
    );
    canvas
      ..drawPath(disc, Paint()..color = const Color(0x1ceee8de))
      ..drawPath(
        lit,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-.45, .25),
            colors: [Color(0xfffbf6ec), Color(0xffdcd5c7)],
          ).createShader(face),
      )
      ..save()
      ..clipPath(lit);
    for (final (dx, dy, k) in const [(-.45, -.2, .26), (-.2, .4, .2), (-.62, .32, .14)]) {
      canvas.drawCircle(
        centre + Offset(dx * r, dy * r),
        r * k,
        Paint()
          ..color = const Color(0x1f8a8172)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .07),
      );
    }
    canvas.restore();
  }

  /// After dark the stadium's lights warm the bottom of the sky.
  static void _stadiumLights(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final ry = math.min(30 * h / 96, h * .31);
    final rx = math.min(w * .6, 234.0);
    for (final x in [.2, .8]) {
      _ellipse(canvas, Offset(w * x, h), rx, ry, const Color(0x40eee8de));
    }
  }

  /// A roof's structure, drawn on its own layer: an [open] roof's crown
  /// clears to the sky, and where the sky runs on up behind the chrome
  /// ([topEdge] off) the structure fades into it rather than stopping at
  /// the scene's edge.
  void _structure(
    Canvas canvas,
    Size size,
    VoidCallback draw, {
    bool open = false,
  }) {
    final rect = Offset.zero & size;
    canvas.saveLayer(rect, Paint());
    draw();
    if (open) {
      canvas.drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.dstOut
          ..shader = RadialGradient(
            center: Alignment.topCenter,
            radius: .75 * math.max(size.width, size.height) / size.shortestSide,
            colors: const [Colors.white, Colors.white, Colors.transparent],
            stops: const [0, .55, 1],
          ).createShader(rect),
      );
    }
    if (!topEdge) {
      canvas.drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Colors.white],
            stops: [0, .35],
          ).createShader(rect),
      );
    }
    canvas.restore();
  }

  /// A closed roof seen from the stands (owner 2026-10-17: the scene "needs
  /// some loving"): the lit field's warmth rising from below, the ribs
  /// arching over and the seams meeting at the crown, and a ring of lamps
  /// hung along the lowest rib. Indoors nothing moves.
  static void _roof(Canvas canvas, Size size, bool dark) {
    final w = size.width, h = size.height;
    final unit = (h / 96).clamp(.75, 1.6);
    _ellipse(
      canvas,
      Offset(w / 2, h),
      w * .7,
      h * .55,
      dark ? const Color(0x47d59662) : const Color(0x99f7ead6),
    );
    _ribs(
      canvas,
      size,
      arcs: dark ? const Color(0x29c8c5d0) : const Color(0x47827567),
      seams: dark ? const Color(0x1ac8c5d0) : const Color(0x2e827567),
    );
    final lamp = dark ? const Color(0xfff7e6c4) : const Color(0xfffffaf0);
    final halo = dark ? const Color(0x66d59662) : const Color(0x8cecc38f);
    final (from, crown, to) = _rib(size, _ribCount - 1);
    final count = math.max(7, (w / 40).round());
    for (var i = 0; i < count; i++) {
      // Short of where the rib meets the stands at either end.
      final t = .16 + .68 * i / (count - 1);
      final at =
          from * ((1 - t) * (1 - t)) + crown * (2 * (1 - t) * t) + to * (t * t);
      canvas.drawCircle(
        at,
        5 * unit,
        Paint()
          ..color = halo
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 * unit),
      );
      canvas.drawCircle(at, 1.6 * unit, Paint()..color = lamp);
    }
  }

  /// How many ribs a roof has.
  static const _ribCount = 5;

  /// Rib [i]'s ends where it meets the stands and its control point: the
  /// board draws them 96 high and 390 across.
  static (Offset, Offset, Offset) _rib(Size size, int i) {
    final w = size.width, h = size.height;
    return (
      Offset(-10 / 390 * w, h),
      Offset(w / 2, (-30 + i * 16) / 96 * h),
      Offset(w + 10 / 390 * w, h),
    );
  }

  /// A roof's ribs arching over from the stands and its seams meeting at
  /// the crown.
  static void _ribs(
    Canvas canvas,
    Size size, {
    required Color arcs,
    required Color seams,
  }) {
    final w = size.width, h = size.height;
    final rib = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = arcs;
    for (var i = 0; i < _ribCount; i++) {
      final (from, crown, to) = _rib(size, i);
      canvas.drawPath(
        Path()
          ..moveTo(from.dx, from.dy)
          ..quadraticBezierTo(crown.dx, crown.dy, to.dx, to.dy),
        rib,
      );
    }
    final seam = Paint()
      ..strokeWidth = 1
      ..color = seams;
    for (final x in [60.0, 130.0, 195.0, 260.0, 330.0]) {
      final at = x / 390 * w;
      canvas.drawLine(
        Offset(at, h),
        Offset(w / 2 + (at - w / 2) * .25, 4 / 96 * h),
        seam,
      );
    }
  }

  @override
  bool shouldRepaint(_SkyPainter old) =>
      old.weather != weather ||
      old.palette.sky != palette.sky ||
      old.settled != settled ||
      old.palette.ground != palette.ground ||
      old.palette.bandEnd != palette.bandEnd ||
      old.palette.middle != palette.middle ||
      old.palette.middleStop != palette.middleStop ||
      old.palette.dark != palette.dark ||
      old.palette.lifted != palette.lifted ||
      old.seed != seed ||
      old.mobile != mobile ||
      old.palette.dim != palette.dim ||
      old.bands != bands ||
      old.seam != seam ||
      old.marksOpacity != marksOpacity ||
      old.stripMix != stripMix ||
      old.transitionWidth != transitionWidth ||
      old.clearLeft != clearLeft ||
      old.clearZone != clearZone ||
      old.marksFloor != marksFloor ||
      old.lightsAt != lightsAt ||
      old.falling != falling ||
      old.topEdge != topEdge;
}

/// Full, card and strip treatments share the authored sky and stage boundaries.
/// Scrolling changes the available extent, not the weather player's identity.
class GameReaderScene extends StatelessWidget {
  const GameReaderScene({
    super.key,
    required this.bundle,
    required this.weather,
    this.playback,
    this.layout = const WeatherSceneLayout(WeatherSceneLayout.fullHeight),
    this.help,
  });
  final GameIdentity bundle;
  final GameHorizon weather;
  final FeaturedWeatherFrame? playback;
  final WeatherSceneLayout layout;

  /// The scene's reading help. At rest it holds the scene's corner; in the
  /// strip it sits inboard of the home identity at the row's spacing, so the
  /// crest keeps its place and the mark keeps its distance.
  final Widget? help;

  @override
  Widget build(BuildContext context) => playback == null
      ? FeaturedWeatherPlayer(
          bundle: bundle,
          weather: weather,
          grid: layout.size == WeatherSceneSize.card,
          builder: (context, frame, _) => buildFrame(context, frame),
        )
      : buildFrame(context, playback!);

  Widget buildFrame(
    BuildContext context,
    FeaturedWeatherFrame frame,
  ) => LayoutBuilder(
    builder: (context, bounds) {
      final scale = (MediaQuery.textScalerOf(context).scale(13) / 13).clamp(
        1.0,
        double.infinity,
      );
      final hero = layout.theme;
      final inset = hero.inset(bounds.maxWidth, scale);
      final contentWidth = math.max(0.0, bounds.maxWidth - inset * 2);
      final narrow = hero.narrow(bounds.maxWidth, scale);
      final height = layout.extent(narrow: narrow) * scale;
      final status = WeatherStageStatus.of(context, bundle, weather, frame);
      // No stages to step through: the conditions line already says so, and
      // a chip repeating it would only say it twice.
      final stageless =
          frame.timeline.stages.isEmpty && weather.scene != HorizonScene.dome;
      // The ground is the card's own body continuing up to the horizon,
      // never a stripe of another tone between the sky and the card.
      final palette = HorizonPalette.frame(
        context,
        frame,
      ).withGround(QuantlaySurfaces.of(context).sheet);
      final groundInk = SceneText.carrierInk(palette.ground);
      final stamp = SceneText.style(context.qlType.kicker);
      // Whether the weather holds across the game; the window it was read
      // from is named only when it falls short of the game.
      final line = weather.conditionsLine;
      final conditions = line.text;
      double measure(String text, TextStyle style, {int? lines}) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: lines,
        )..layout(maxWidth: contentWidth);
        final height = painter.height;
        painter.dispose();
        return height;
      }

      final stageExtent =
          8 +
          (narrow
              ? 44 +
                    3 +
                    measure(status.label, context.qlType.body) +
                    (frame.timeline.groups.length > 1
                        ? 4 +
                              measure(
                                '${frame.timeline.groups.length} STAGES',
                                stamp,
                              )
                        : 0)
              : math.max(44.0, measure(status.label, context.qlType.body)));
      final media = TeamMedia.cached;
      final awayName = media?.name(bundle.awayCode, bundle.away) ?? bundle.away;
      final homeName = media?.name(bundle.homeCode, bundle.home) ?? bundle.home;
      final nameWidth = hero.centerStages
          ? contentWidth * .3 - layout.crest - hero.identityGap
          : (contentWidth - 24) / 2;
      final showNames =
          !narrow &&
          layout.height >= layout.theme.fullHeight - 16 &&
          _teamNameFits(
            context,
            awayName,
            nameWidth,
            style: context.qlType.body,
          ) &&
          _teamNameFits(
            context,
            homeName,
            nameWidth,
            style: context.qlType.body,
          );
      final namesExtent = !hero.centerStages && showNames
          ? measure(awayName, context.qlType.bodyLarge) + 4 * scale
          : 0.0;
      // A centred scene carries everything in its sky; nothing sits beneath
      // it, so it keeps no ground band.
      final bodyExtent = hero.reader || hero.centerStages
          ? 0.0
          : (hero.seamClearance + 8) * scale +
                namesExtent +
                (hero.centerStages ? 0 : measure(conditions, stamp, lines: 2)) +
                (hero.centerStages ? 0 : stageExtent);
      final roomy =
          layout.chips &&
          height >=
              (hero.reader
                  ? (narrow ? 174 : 108) * scale
                  : bodyExtent +
                        (hero.centerStages
                                ? narrow
                                      ? 150
                                      : 114
                                : 72) *
                            scale);
      // The reader band and every strip show the crest alone.
      final markOnly = layout.markOnly || (hero.reader && !roomy);
      final skyExtent = roomy ? height - bodyExtent : height;
      final inlineStages =
          layout.keepStageControls && layout.chips && !roomy && !narrow;
      final arrival = frame.arrival;
      HorizonPalette arrive(HorizonPalette target) => target.arriving(
        QuantlaySurfaces.of(context).band,
        skyT: arrival.sky,
        driftT: arrival.drift,
      );

      final bands = [
        for (final band in frame.visualBands)
          (
            band.weather,
            arrive(
              band.value(
                (stage) => HorizonPalette.stage(context, stage, weather),
                HorizonPalette.mix,
              ),
            ),
            band.share,
          ),
      ];
      final seam = WeatherSeam(
        stages: [
          for (final band in frame.visualBands)
            (
              band.share,
              band.value(
                (weather) => WeatherMotion(weather).severity,
                (a, b, t) => a + (b - a) * t,
              ),
            ),
        ],
        viewportWidth: MediaQuery.sizeOf(context).width,
        indoor: weather.scene == HorizonScene.dome,
        amplitudeLimit: layout.seamLimit * arrival.seam,
      );
      final stageAxis = WeatherStageAxis(
        bands.map((b) => b.$3).toList(),
        transitionWidth: hero.stageTransitionWidth,
      );
      HorizonPalette at(double x) => stageAxis.sample(
        x,
        bands.map((b) => b.$2).toList(),
        HorizonPalette.mix,
      );

      Color inkAt(double x) => layout.weather
          ? SceneText.carrierInk(at(x).sky)
          : context.qlScheme.onSurface;
      // The sky a line crosses, top and horizon, at each point it spans.
      List<Color> grounds(List<double> across) => [
        for (final x in across) ...at(x).ramp,
      ];
      final kickoff = weather.kickoff ?? weather.reading?.kickoffAt;
      final shortTime = kickoff != null
          ? GameClock.readerLabel(kickoff, compact: true)
          : weather.kickoffLabel ?? 'Time unavailable';
      final shortConditions = status.label
          .replaceAll(',', '')
          .split(' ')
          .take(2)
          .join(' ');
      final identityExtent = roomy
          ? (showNames ? 84 : 68) * scale
          : inlineStages
          ? height
          : math.min(64 * scale, height - (layout.chips ? 44 * scale : 0));
      // Through the collapse the resting rows fade before the layout turns
      // to the strip and the strip's own lines fade in after it, so the text
      // never jumps from one form to the other; the identity row keeps the
      // centre of whatever band is left.
      final collapseT = hero.fullHeight <= hero.stripHeight
          ? 1.0
          : ((hero.fullHeight - layout.height) /
                    (hero.fullHeight - hero.stripHeight))
                .clamp(0.0, 1.0);
      final roomyAtRest =
          layout.size == WeatherSceneSize.full &&
          hero.fullHeight * scale >=
              (hero.reader
                  ? (narrow ? 174 : 108) * scale
                  : bodyExtent +
                        (hero.centerStages
                                ? narrow
                                      ? 150
                                      : 114
                                : 72) *
                            scale);
      final restFade = (1 - collapseT / .5).clamp(0.0, 1.0);
      final stripFade = roomyAtRest
          ? ((collapseT - .35) / .25).clamp(0.0, 1.0)
          : 1.0;
      Color fade(Color c, double f) =>
          f >= 1 ? c : c.withValues(alpha: c.a * f);
      final chipsExtent = layout.chips && !inlineStages && !roomy
          ? 44 * scale
          : 0.0;
      final identityTop = roomy
          ? (hero.reader ? 8 : 12) * scale
          : math.max(0.0, (height - chipsExtent - identityExtent) / 2);
      return SizedBox(
        key: frame.bandKey,
        height: height,
        child: ColoredBox(
          color: palette.ground,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                height: skyExtent,
                child: RepaintBoundary(
                  key: const ValueKey('featured-scene'),
                  child: ExcludeSemantics(
                    child: SceneMotion(
                      enabled:
                          layout.marksOpacity > 0 &&
                          bands.any((b) => WeatherMotion(b.$1).active),
                      minimumHeight: WeatherSceneLayout.loopsFloor * scale,
                      builder: (context, clock) => layout.weather
                          ? SkyCrossfade(
                              key: ValueKey(bundle.member.gameId),
                              signature: SkyCrossfade.of(weather),
                              child: CustomPaint(
                                key: ValueKey(
                                  frame.heldStage != null
                                      ? 'featured-weather-held'
                                      : frame.pending || frame.arrivalPending
                                      ? 'featured-weather-pending'
                                      : frame.settled &&
                                            (frame.arrival.complete ||
                                                frame.arrival.reduced)
                                      ? 'featured-weather-settled'
                                      : 'featured-weather-playing',
                                ),
                                painter: _SkyPainter(
                                  frame.current,
                                  palette,
                                  seed: _sceneSeed(bundle.member.gameId),
                                  settled: frame.settled,
                                  bands: bands,
                                  clock: clock,
                                  mobile: narrow,
                                  seam: layout.seamLimit > 0 ? seam : null,
                                  marksOpacity:
                                      layout.marksOpacity * arrival.loops,
                                  stripMix: layout.stripMix,
                                  transitionWidth: hero.stageTransitionWidth,
                                  // The words print over the middle of the
                                  // sky and the identities hold its top
                                  // corners: weather keeps off the one, the
                                  // sun and moon sit low beside the other.
                                  clearZone: Rect.fromCenter(
                                    center: Offset(bounds.maxWidth / 2, 0),
                                    width: math.min(
                                      bounds.maxWidth * .6,
                                      24 +
                                          [
                                            _lineWidth(
                                              context,
                                              (weather.venue?.stadium ?? '')
                                                  .toUpperCase(),
                                              context.qlType[hero.placeRole],
                                            ),
                                            _lineWidth(
                                              context,
                                              weather.kickoffLabel ?? shortTime,
                                              context.qlType[hero.dateRole],
                                            ),
                                            _lineWidth(
                                              context,
                                              conditions,
                                              stamp,
                                            ),
                                          ].reduce(math.max),
                                    ),
                                    height: 2 * (identityTop + identityExtent),
                                  ),
                                  lightsAt: const Offset(.81, .62),
                                ),
                              ),
                            )
                          : ColoredBox(
                              color: QuantlayColors.quietOf(context.qlScheme),
                            ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: roomy && hero.centerStages && !narrow
                    ? math.max(inset, 56)
                    : inset,
                right: roomy && hero.centerStages ? math.max(inset, 56) : inset,
                top: identityTop,
                height: identityExtent,
                child: FutureBuilder<TeamMedia>(
                  future: TeamMedia.load(),
                  initialData: TeamMedia.cached,
                  builder: (context, media) {
                    Widget team(String code, {required bool home}) {
                      final plate = context.qlHeroHeader.controlGround(
                        at(home ? .95 : .05).sky,
                      );
                      // The crest on the page's own ground, light or dark
                      // with the theme, so a logo reads whole on any sky;
                      // never white, which is the market price's. The few
                      // crests that fail on a dark ground take the rule's
                      // fix (QCrestRule).
                      final crest = QCrestMark(
                        code,
                        key: ValueKey('game-scene-crest-$code'),
                        size: layout.crest,
                        ground: at(home ? .95 : .05).sky,
                        grounded: true,
                        reveal: (artwork) => QArrivalReveal(
                          progress: arrival.identity,
                          rise: arrival.rise,
                          child: artwork,
                        ),
                      );
                      // The strip shows the crest alone; it keeps the team's
                      // name for assistive readers.
                      final mark = markOnly
                          ? Semantics(
                              container: true,
                              label: code,
                              child: crest,
                            )
                          : crest;
                      return SizedBox(
                        width: roomy && !narrow ? contentWidth * .3 : null,
                        child: Align(
                          alignment: home
                              ? Alignment.topRight
                              : Alignment.topLeft,
                          widthFactor: 1,
                          heightFactor: 1,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: home
                                ? CrossAxisAlignment.end
                                : CrossAxisAlignment.start,
                            children: [
                              if (roomy)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: plate,
                                    borderRadius: BorderRadius.circular(
                                      context.qlShapes.xs,
                                    ),
                                  ),
                                  child: Text(
                                    home ? 'HOME' : 'AWAY',
                                    style: context.qlType[QTypeRole.sceneBadge]
                                        .copyWith(
                                          color: SceneText.carrierInk(plate),
                                        ),
                                  ),
                                ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                spacing: roomy
                                    ? narrow
                                          ? 3
                                          : hero.identityGap
                                    : 4,
                                children: [
                                  if (!home) mark,
                                  if (!markOnly)
                                    QArrivalReveal(
                                      progress: arrival.identity,
                                      rise: arrival.rise,
                                      child: Text(
                                        code,
                                        key: ValueKey('game-scene-team-$code'),
                                        style: context
                                            .qlType[roomy
                                                ? narrow
                                                      ? hero.narrowIdentityRole
                                                      : hero.identityRole
                                                : hero.stripIdentityRole]
                                            .copyWith(
                                              color: inkAt(home ? .95 : .05),
                                            ),
                                      ),
                                    ),
                                  if (home) mark,
                                ],
                              ),
                              if (roomy && hero.centerStages && showNames)
                                Padding(
                                  padding: EdgeInsets.only(
                                    left: home
                                        ? 0
                                        : layout.crest + hero.identityGap,
                                    right: home
                                        ? layout.crest + hero.identityGap
                                        : 0,
                                  ),
                                  child: Text(
                                    home ? homeName : awayName,
                                    maxLines: 1,
                                    key: ValueKey('game-scene-name-$code'),
                                    style: context.qlType.body.copyWith(
                                      color: fade(
                                        inkAt(home ? .95 : .05),
                                        restFade,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    }

                    final centre = Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: context.qlSpacing.horizontal(QSpace.tight),
                      ),
                      child: Tooltip(
                        message:
                            '${weather.venue?.stadium ?? 'Venue unavailable'} · ${weather.kickoffLabel ?? shortTime}',
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (roomy)
                              Text(
                                (weather.venue?.stadium ?? 'Venue unavailable')
                                    .toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                key: const ValueKey('game-scene-stadium'),
                                textAlign: TextAlign.center,
                                style: context.qlType[hero.placeRole].copyWith(
                                  color: fade(inkAt(.5), restFade),
                                ),
                              ),
                            Text(
                              roomy && !narrow
                                  ? weather.kickoffLabel ?? shortTime
                                  : !narrow
                                  ? '${weather.venue?.stadium ?? 'Venue unavailable'} · $shortTime'
                                  : shortTime,
                              key: const ValueKey('game-scene-kickoff'),
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.qlType[hero.dateRole].copyWith(
                                color: fade(
                                  inkAt(.5),
                                  roomy ? restFade : stripFade,
                                ),
                              ),
                            ),
                            if (!roomy &&
                                layout.weather &&
                                (narrow ||
                                    layout.fullConditions ||
                                    inlineStages))
                              layout.keepStageControls || layout.fullConditions
                                  ? _ConditionsText(
                                      line,
                                      textKey: const ValueKey(
                                        'game-scene-conditions',
                                      ),
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      style: context.qlType[hero.conditionsRole]
                                          .copyWith(
                                            color: fade(inkAt(.5), stripFade),
                                          ),
                                      grounds: grounds(const [.3, .5, .7]),
                                      opacity: stripFade,
                                    )
                                  : Text(
                                      shortConditions,
                                      key: const ValueKey(
                                        'game-scene-conditions',
                                      ),
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: context.qlType[hero.conditionsRole]
                                          .copyWith(
                                            color: fade(inkAt(.5), stripFade),
                                          ),
                                    ),
                          ],
                        ),
                      ),
                    );
                    final trailing = <Widget>[
                      if (!roomy &&
                          !narrow &&
                          layout.weather &&
                          !layout.fullConditions &&
                          !inlineStages)
                        Padding(
                          padding: EdgeInsets.only(
                            right: context.qlSpacing.horizontal(QSpace.snug),
                          ),
                          child: Text(
                            shortConditions.toUpperCase(),
                            key: const ValueKey('game-scene-conditions'),
                            style: context.qlType[hero.conditionsRole].copyWith(
                              color: fade(inkAt(.9), stripFade),
                            ),
                          ),
                        ),
                      // No stages to step through: the conditions line says
                      // so already, so no chip repeats it.
                      if (inlineStages && !stageless)
                        Padding(
                          padding: EdgeInsets.only(
                            right: context.qlSpacing.horizontal(QSpace.tight),
                          ),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: math.min(
                                contentWidth * .42,
                                320 * scale,
                              ),
                            ),
                            child: WeatherStageControls(
                              bundle: bundle,
                              weather: weather,
                              playback: frame,
                              ink: inkAt(.8),
                              ground: at(.8).sky,
                              compact: true,
                              centered: true,
                            ),
                          ),
                        ),
                      // The help lives in the header in both states,
                      // inboard of the home identity: beside its badge at
                      // rest, beside its code in the strip. Once the scene
                      // has collapsed to the strip it explains a sky that
                      // is out of view, so it stays in place, disabled.
                      if (help != null)
                        Padding(
                          padding: EdgeInsets.only(
                            right: context.qlSpacing.horizontal(QSpace.snug),
                          ),
                          child: QInfoScope(
                            enabled: collapseT < 1,
                            child: help!,
                          ),
                        ),
                      team(bundle.homeCode, home: true),
                    ];
                    if (!roomy) {
                      // The strip and the reader band: the marks at the
                      // edges, the venue on the band's own centre line, and
                      // the conditions control packed at the end.
                      return CustomMultiChildLayout(
                        delegate: _ThreeAcross(
                          gap: context.qlSpacing.horizontal(QSpace.tight),
                          minimumCentre: 200 * scale,
                        ),
                        children: [
                          LayoutId(
                            id: _Across.start,
                            child: team(bundle.awayCode, home: false),
                          ),
                          LayoutId(id: _Across.centre, child: centre),
                          LayoutId(
                            id: _Across.end,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: trailing,
                            ),
                          ),
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: hero.centerStages
                          ? CrossAxisAlignment.start
                          : CrossAxisAlignment.center,
                      children: [
                        team(bundle.awayCode, home: false),
                        if ((narrow || hero.reader) && hero.centerStages)
                          const Spacer()
                        else
                          Expanded(child: centre),
                        ...trailing,
                      ],
                    );
                  },
                ),
              ),
              if (roomy && hero.centerStages)
                Positioned(
                  left: inset,
                  right: inset,
                  // Wide, the venue's two lines sit in the identity row and
                  // the conditions follow them one small step under, wherever
                  // those lines end: never a fixed depth that leaves a hole.
                  top: hero.reader
                      ? (narrow ? 76 : 8) * scale
                      : narrow
                      ? 80 * scale
                      : identityTop +
                            measure(
                              (weather.venue?.stadium ?? 'Venue unavailable')
                                  .toUpperCase(),
                              context.qlType[hero.placeRole],
                              lines: 1,
                            ) +
                            measure(
                              weather.kickoffLabel ?? shortTime,
                              context.qlType[hero.dateRole],
                              lines: 1,
                            ) +
                            8 * scale,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (narrow || hero.reader) ...[
                        Text(
                          (weather.venue?.stadium ?? 'Venue unavailable')
                              .toUpperCase(),
                          key: const ValueKey('game-scene-stadium'),
                          textAlign: TextAlign.center,
                          style: context.qlType[hero.placeRole].copyWith(
                            color: fade(inkAt(.5), restFade),
                          ),
                        ),
                        Text(
                          weather.kickoffLabel ?? shortTime,
                          key: const ValueKey('game-scene-kickoff'),
                          textAlign: TextAlign.center,
                          style: context.qlType[hero.dateRole].copyWith(
                            color: fade(inkAt(.5), restFade),
                          ),
                        ),
                        SizedBox(height: hero.reader ? 4 : 8),
                      ],
                      _ConditionsText(
                        line,
                        textKey: const ValueKey('game-scene-conditions'),
                        textAlign: TextAlign.center,
                        style: stamp.copyWith(color: fade(inkAt(.5), restFade)),
                        grounds: grounds(const [.25, .5, .75]),
                        opacity: restFade,
                      ),
                      if (!stageless) SizedBox(height: hero.reader ? 4 : 8),
                      if (!stageless)
                        Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: narrow
                                  ? contentWidth
                                  : contentWidth * .6,
                            ),
                            child: WeatherStageControls(
                              bundle: bundle,
                              weather: weather,
                              playback: frame,
                              ink: fade(inkAt(.5), restFade),
                              ground: fade(at(.5).sky, restFade),
                              compact: true,
                              centered: true,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              if (roomy)
                Positioned(
                  left: inset,
                  right: inset,
                  top: skyExtent + hero.seamClearance * scale,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (showNames && !hero.centerStages) ...[
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                awayName,
                                maxLines: 1,
                                style: context.qlType.bodyLarge.copyWith(
                                  color: fade(groundInk, restFade),
                                ),
                              ),
                            ),
                            const SizedBox(width: 24),
                            Expanded(
                              child: Text(
                                homeName,
                                maxLines: 1,
                                textAlign: TextAlign.right,
                                style: context.qlType.bodyLarge.copyWith(
                                  color: fade(groundInk, restFade),
                                ),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(height: 4 * scale),
                      ],
                      if (!hero.centerStages)
                        _ConditionsText(
                          line,
                          textKey: const ValueKey('game-scene-conditions'),
                          maxLines: 2,
                          style: stamp.copyWith(
                            color: fade(groundInk, restFade),
                          ),
                          grounds: [palette.ground],
                          opacity: restFade,
                        ),
                      if (!hero.centerStages && !stageless)
                        WeatherStageControls(
                          bundle: bundle,
                          weather: weather,
                          playback: frame,
                          ink: fade(groundInk, restFade),
                        ),
                    ],
                  ),
                )
              else if (layout.chips && !inlineStages && !stageless)
                Positioned(
                  left: inset,
                  right: inset,
                  bottom: 0,
                  height: 44 * scale,
                  child: WeatherStageControls(
                    bundle: bundle,
                    weather: weather,
                    playback: frame,
                    ink: fade(inkAt(.5), stripFade),
                    ground: fade(at(.5).sky, stripFade),
                    compact: true,
                  ),
                ),
              if (layout.replay &&
                  frame.replay != null &&
                  (hero.reader || skyExtent >= identityExtent + 44))
                Positioned(
                  right: hero.centerStages ? 12 : math.max(0, inset - 7),
                  top: hero.centerStages
                      ? 4
                      : skyExtent - 44 - seam.troughDepth,
                  child: SceneReplayButton(
                    key: const ValueKey('game-scene-replay'),
                    ink: SceneText.carrierInk(at(.9).bandEnd),
                    ground: at(.9).sky,
                    onPressed: frame.replay!,
                  ),
                ),
              if (status.live && !layout.chips)
                Positioned(
                  right: 4,
                  top: 4,
                  child: Semantics(
                    label: 'Game in progress',
                    child: Container(
                      key: const ValueKey('game-scene-live'),
                      width: 4,
                      height: 4,
                      decoration: BoxDecoration(
                        color: context.qlScheme.error,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

/// The compact hero's scene band: the recorded sky, both marks with their
/// codes, the venue and kickoff, and the conditions line the desktop prints.
/// Only the compact game reader builds this; every other scene composition
/// is untouched.
class CompactGameSceneBand extends StatelessWidget {
  const CompactGameSceneBand({
    super.key,
    required this.bundle,
    required this.weather,
    required this.frame,
    this.help,
  });
  final GameIdentity bundle;
  final GameHorizon weather;
  final FeaturedWeatherFrame frame;
  final Widget? help;
  static const height = 132.0;
  static const crest = 28.0;
  static const inset = 20.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final scale = (MediaQuery.textScalerOf(context).scale(13) / 13).clamp(
        1.0,
        double.infinity,
      );
      final hero = context.qlHeroHeader.forReader(bounds.maxWidth, scale);
      const extent = height;
      final layout = WeatherSceneLayout(
        extent,
        size: WeatherSceneSize.full,
        theme: hero,
      );
      final status = WeatherStageStatus.of(context, bundle, weather, frame);
      final palette = HorizonPalette.frame(
        context,
        frame,
      ).withGround(QuantlayColors.paperOf(context.qlScheme));
      final arrival = frame.arrival;
      HorizonPalette arrive(HorizonPalette target) => target.arriving(
        QuantlaySurfaces.of(context).band,
        skyT: arrival.sky,
        driftT: arrival.drift,
      );

      final bands = [
        for (final band in frame.visualBands)
          (
            band.weather,
            arrive(
              band.value(
                (stage) => HorizonPalette.stage(context, stage, weather),
                HorizonPalette.mix,
              ),
            ),
            band.share,
          ),
      ];
      final seam = WeatherSeam(
        stages: [
          for (final band in frame.visualBands)
            (
              band.share,
              band.value(
                (weather) => WeatherMotion(weather).severity,
                (a, b, t) => a + (b - a) * t,
              ),
            ),
        ],
        viewportWidth: MediaQuery.sizeOf(context).width,
        indoor: weather.scene == HorizonScene.dome,
        amplitudeLimit: layout.seamLimit * arrival.seam,
      );
      final stageAxis = WeatherStageAxis(
        bands.map((b) => b.$3).toList(),
        transitionWidth: hero.stageTransitionWidth,
      );
      HorizonPalette at(double x) => stageAxis.sample(
        x,
        bands.map((b) => b.$2).toList(),
        HorizonPalette.mix,
      );
      Color inkAt(double x) => SceneText.carrierInk(at(x).sky);
      // The sky a line crosses, top and horizon, at each point it spans.
      List<Color> grounds(List<double> across) => [
        for (final x in across) ...at(x).ramp,
      ];
      // The desktop's own conditions line, band and strip alike.
      final line = weather.conditionsLine;
      Widget team(String code, {required bool home}) {
        // The desktop scene's own crest, a step larger for the thumb; the
        // same mark, and the same rule, on every scene.
        final size = math.max(layout.crest, 34.0);
        final mark = QCrestMark(
          code,
          key: ValueKey('game-scene-crest-$code'),
          size: size,
          ground: at(home ? .95 : .05).sky,
          grounded: true,
          reveal: (artwork) => QArrivalReveal(
            progress: arrival.identity,
            rise: arrival.rise,
            child: artwork,
          ),
        );
        final label = QArrivalReveal(
          progress: arrival.identity,
          rise: arrival.rise,
          child: Text(
            code,
            key: ValueKey('game-scene-team-$code'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.qlType.headline.copyWith(
              color: inkAt(home ? .95 : .05),
            ),
          ),
        );
        return Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            if (!home) mark,
            Flexible(child: label),
            if (home) mark,
          ],
        );
      }

      // The recorded sky at the band's height.
      final sky = Positioned.fill(
        child: RepaintBoundary(
          key: const ValueKey('featured-scene'),
          child: ExcludeSemantics(
            child: SceneMotion(
              enabled:
                  layout.marksOpacity > 0 &&
                  bands.any((b) => WeatherMotion(b.$1).active),
              minimumHeight: WeatherSceneLayout.loopsFloor * scale,
              builder: (context, clock) => SkyCrossfade(
                key: ValueKey(bundle.member.gameId),
                signature: SkyCrossfade.of(weather),
                child: CustomPaint(
                  key: ValueKey(
                    frame.heldStage != null
                        ? 'featured-weather-held'
                        : frame.pending || frame.arrivalPending
                        ? 'featured-weather-pending'
                        : frame.settled &&
                              (frame.arrival.complete ||
                                  frame.arrival.reduced)
                        ? 'featured-weather-settled'
                        : 'featured-weather-playing',
                  ),
                  painter: _SkyPainter(
                    frame.current,
                    palette,
                    seed: _sceneSeed(bundle.member.gameId),
                    settled: frame.settled,
                    bands: bands,
                    clock: clock,
                    mobile: true,
                    seam: layout.seamLimit > 0 ? seam : null,
                    marksOpacity: layout.marksOpacity * arrival.loops,
                    stripMix: layout.stripMix,
                    transitionWidth: hero.stageTransitionWidth,
                    // The crests and codes hold the band's top corners and
                    // the venue its middle: the lights sit in the sky
                    // between the codes, and weather keeps off the venue.
                    clearZone: Rect.fromCenter(
                      center: Offset(bounds.maxWidth / 2, extent / 2),
                      width:
                          24 +
                          _lineWidth(
                            context,
                            (weather.venue?.stadium ?? '').toUpperCase(),
                            context.qlType[hero.placeRole],
                          ),
                      height: extent * 2,
                    ),
                    lightsAt: const Offset(.5, .22),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      return SizedBox(
        key: frame.bandKey,
        height: height,
        child: ColoredBox(
          color: palette.ground,
          child: Stack(
            children: [
              sky,
              Positioned(
                left: inset,
                right: inset,
                top: inset,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  // Away at the left edge, home at the right edge.
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(child: team(bundle.awayCode, home: false)),
                    const SizedBox(width: 8),
                    Flexible(child: team(bundle.homeCode, home: true)),
                  ],
                ),
              ),
              // The venue and the kickoff, centred between the identity row
              // and the conditions line, in the desktop's own place and date
              // roles.
              Positioned(
                left: inset,
                right: inset,
                top: inset + 34 + 6,
                child: Builder(
                  builder: (context) {
                    final kickoff =
                        weather.kickoff ?? weather.reading?.kickoffAt;
                    // The date alone: on a phone the week's finder above
                    // already says the time, lit on its jump.
                    final date = kickoff != null
                        ? GameClock.readerDate(kickoff)
                        : weather.kickoffLabel?.split(' · ').first ??
                              'Time unavailable';
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          (weather.venue?.stadium ?? 'Venue unavailable')
                              .toUpperCase(),
                          key: const ValueKey('compact-scene-stadium'),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.qlType[hero.placeRole].copyWith(
                            color: inkAt(.5),
                          ),
                        ),
                        Text(
                          date,
                          key: const ValueKey('compact-scene-kickoff'),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.qlType[hero.dateRole].copyWith(
                            color: inkAt(.5),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              // Whether the weather holds, as the desktop line says it.
              Positioned(
                left: inset,
                right: help == null ? inset : inset + 44,
                bottom: 14,
                child: _ConditionsText(
                  line,
                  textKey: const ValueKey('game-scene-conditions'),
                  maxLines: 1,
                  style: context.qlType.body.copyWith(color: inkAt(.05)),
                  grounds: grounds(const [.05, .5, .85]),
                ),
              ),
              if (help != null) Positioned(right: 4, bottom: 4, child: help!),
              if (status.live)
                Positioned(
                  right: 4,
                  top: 4,
                  child: Semantics(
                    label: 'Game in progress',
                    // The site's one pulsing mark, for a game in play.
                    child: const QLivePip(
                      key: ValueKey('game-scene-live'),
                      size: 4,
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}

enum _Across { start, centre, end }

/// The marks at the edges; the centre on the row's own centre line when the
/// symmetric band between the two groups can hold it, otherwise in the
/// middle of whatever room is left between them.
class _ThreeAcross extends MultiChildLayoutDelegate {
  _ThreeAcross({required this.gap, required this.minimumCentre});
  final double gap, minimumCentre;

  @override
  void performLayout(Size size) {
    final loose = BoxConstraints.loose(size);
    final start = layoutChild(_Across.start, loose);
    final end = layoutChild(_Across.end, loose);
    final symmetric = size.width - 2 * (math.max(start.width, end.width) + gap);
    final between = math.max(
      0.0,
      size.width - start.width - end.width - 2 * gap,
    );
    final centred = symmetric >= minimumCentre;
    final centre = layoutChild(
      _Across.centre,
      BoxConstraints(
        maxWidth: math.max(0.0, centred ? symmetric : between),
        maxHeight: size.height,
      ),
    );
    double top(Size child) => (size.height - child.height) / 2;
    positionChild(_Across.start, Offset(0, top(start)));
    positionChild(_Across.end, Offset(size.width - end.width, top(end)));
    positionChild(
      _Across.centre,
      Offset(
        centred
            ? (size.width - centre.width) / 2
            : start.width + gap + (between - centre.width) / 2,
        top(centre),
      ),
    );
  }

  @override
  bool shouldRelayout(_ThreeAcross oldDelegate) =>
      gap != oldDelegate.gap || minimumCentre != oldDelegate.minimumCentre;
}

/// The scene at the top of a game card ("The 1a hero card, without paths",
/// 4a, and its dark form, 5a): the sky over the kickoff with its
/// temperature and conditions at the left, on clean sky, and where and when
/// at the bottom right. A forecast that turns during the game lays its sky
/// along the game clock and adds the quarter strip beneath ("Pregame: the
/// forecast across four quarters", 6a); a steady one is a single scene.
class CardWeatherScene extends StatelessWidget {
  const CardWeatherScene({
    super.key,
    required this.bundle,
    required this.weather,
    required this.frame,
    this.bleed = false,
    this.head,
    this.onSky,
  });
  final GameIdentity bundle;
  final GameHorizon weather;
  final FeaturedWeatherFrame frame;

  /// A bleeding scene's sky after each frame that draws it, whole: its
  /// colours along its top edge, start to end, which the iOS app carries up
  /// behind the chrome, and the scene in miniature, which the status bar
  /// keeps once the page has scrolled it away ([SceneSky]).
  final ValueChanged<SceneSky>? onSky;

  /// The phone game page's scene, full bleed (owner 2026-10-17: "for the
  /// hero card on the game page … a full bleed"): the page's week and help
  /// at its head on the sky ([head]), where and when, the kickoff's
  /// temperature large, the conditions, and the game's quarters along a
  /// timeline at its foot ([QuantlayHeroHeaderTheme.bleedHeight]).
  final bool bleed;

  /// The page's own row at a bleeding scene's head, given the sky's ink at
  /// its start and at its end.
  final Widget Function(BuildContext context, Color start, Color end)? head;

  /// The board's heights: the scene alone, and with the quarter strip.
  static const height = 96.0, forecastHeight = 120.0, strip = 26.0;

  /// The board's clean sky for its words.
  static const clearLeft = 150.0;

  static double contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return (math.max(x, y) + .05) / (math.min(x, y) + .05);
  }

  /// While the game is in play, the stretch of the forecast the game is in
  /// now, on the feed's clock; null before kickoff, after it, or with no
  /// forecast over the game.
  static (HorizonPeriod, String)? liveMoment(
    BuildContext context,
    GameIdentity bundle,
    GameHorizon weather,
  ) {
    final feed = QuantlayLiveScope.maybeOf(context);
    final score = feed == null ? null : WeekGames.scoreFor(bundle, feed.scores);
    if (score == null || !feed!.scoreIsLive(score)) return null;
    final periods = weather.periods;
    if (periods.isEmpty) return null;
    final now = feed.clock();
    final period =
        periods
            .where((p) => !now.isBefore(p.start) && now.isBefore(p.end))
            .firstOrNull ??
        (now.isBefore(periods.first.start) ? periods.first : periods.last);
    return (period, score.status);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      // In play, the scene is the game's present: one sky, the stretch of
      // the forecast the game is in, fading to the next as the game reaches
      // it. Before kickoff it is the whole game laid along its clock.
      final moment = liveMoment(context, bundle, weather);
      final shown = moment == null ? weather : weather.during(moment.$1);
      final caption = moment == null
          ? SceneCaption.of(weather)
          : SceneCaption.during(weather, moment.$1, moment: moment.$2);
      final scale = (MediaQuery.textScalerOf(context).scale(13) / 13).clamp(
        1.0,
        2.0,
      );
      // Every outdoor game with a forecast shows its quarters along the
      // foot; only a turning one lays its sky along the clock.
      final changes = caption.changes;
      final quartered = caption.quarters.isNotEmpty;
      // In play, a bleeding scene holds the game's field under its sky
      // (owner 2026-10-17, the live scene's specs).
      final feed = QuantlayLiveScope.maybeOf(context);
      final state = feed?.liveFor(bundle.member.gameId);
      final playing = bleed && !(feed?.preview ?? true) && state != null && state.inPlay
          ? state
          : null;
      final extent =
          (playing != null
              ? QuantlayHeroHeaderTheme.liveHeight
              : bleed
              ? QuantlayHeroHeaderTheme.bleedHeight
              : quartered
              ? forecastHeight
              : height) *
          scale;
      // Bleeding, the quarters ride the sky on their timeline: no strip.
      final stripExtent = quartered && !bleed ? strip * scale : 0.0;
      final hero = context.qlHeroHeader.forReader(bounds.maxWidth, scale);
      final arrival = frame.arrival;
      final palette = moment == null
          ? HorizonPalette.frame(context, frame)
          : HorizonPalette.of(context, shown);
      HorizonPalette arrive(HorizonPalette target) => target.arriving(
        QuantlaySurfaces.of(context).band,
        skyT: arrival.sky,
        driftT: arrival.drift,
      );
      final bands = moment == null
          ? [
              for (final band in frame.visualBands)
                (
                  band.weather,
                  arrive(
                    band.value(
                      (stage) => HorizonPalette.stage(context, stage, weather),
                      HorizonPalette.mix,
                    ),
                  ),
                  band.share,
                ),
            ]
          : [(shown, arrive(palette), 1.0)];
      final stageAxis = WeatherStageAxis(
        bands.map((b) => b.$3).toList(),
        transitionWidth: hero.stageTransitionWidth,
      );
      HorizonPalette at(double x) => stageAxis.sample(
        x,
        bands.map((b) => b.$2).toList(),
        HorizonPalette.mix,
      );
      final left = at(.05), right = at(.95);
      final ink = SceneText.carrierInk(left.sky);
      // The board's quieter ink for the conditions, where it reads at 4.5:1
      // on the sky it crosses; the full ink where it would not.
      Color quiet(HorizonPalette under, Color full) {
        final light = full.computeLuminance() > .5;
        final candidate = light
            ? const Color(0xffc8c5d0)
            : const Color(0xff25434a);
        return under.ramp.every((c) => contrast(candidate, c) >= 4.5)
            ? candidate
            : full;
      }

      final type = context.qlType;
      final dark = context.qlScheme.brightness == Brightness.dark;
      final mono = type.dataLarge;
      final sky = Positioned.fill(
        child: RepaintBoundary(
          key: const ValueKey('card-scene-sky'),
          child: ExcludeSemantics(
            child: SceneMotion(
              enabled:
                  arrival.loops > 0 &&
                  bands.any((b) => WeatherMotion(b.$1).active),
              minimumHeight: WeatherSceneLayout.loopsFloor * scale,
              builder: (context, clock) => SkyCrossfade(
                key: ValueKey(bundle.member.gameId),
                signature: SkyCrossfade.of(shown),
                child: CustomPaint(
                  painter: _SkyPainter(
                    moment == null ? frame.current : shown,
                    palette,
                    seed: _sceneSeed(bundle.member.gameId),
                    settled: frame.settled,
                    bands: bands,
                    clock: clock,
                    mobile: true,
                    marksOpacity: arrival.loops,
                    transitionWidth: hero.stageTransitionWidth,
                    clearLeft: clearLeft * scale,
                    // Over a forecast that turns, the sun keeps to the
                    // kickoff's sky; the strip below it keeps no weather.
                    marksFloor: (extent - stripExtent) / extent,
                    // The bleeding scene's sky runs on up behind the chrome:
                    // no line where it would have met it.
                    topEdge: !bleed,
                    lightsAt: changes
                        ? Offset(
                            math
                                .max(.4, (bands.firstOrNull?.$3 ?? 1) - .12)
                                .clamp(.4, .81),
                            .33,
                          )
                        : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      if (bleed) {
        if (onSky case final report?) {
          // The sky's colour along the top edge, as the bands draw it there.
          // Finely enough that a stage's turn across the scene carries up.
          final top = [for (var i = 0; i <= 20; i++) at(i / 20).ramp.first];
          // The scene in miniature: its sky and marks, still, the lights
          // between the status bar's island and its icons.
          final mini = ExcludeSemantics(
            child: CustomPaint(
              painter: _SkyPainter(
                moment == null ? frame.current : shown,
                palette,
                seed: _sceneSeed(bundle.member.gameId),
                settled: frame.settled,
                bands: bands,
                mobile: true,
                transitionWidth: hero.stageTransitionWidth,
                topEdge: false,
                lightsAt: const Offset(.71, .5),
              ),
            ),
          );
          final sky = SceneSky(
            top: top,
            shown: 1,
            mini: mini,
            drawn: [
              bundle.member.gameId,
              SkyCrossfade.of(shown),
              moment?.$1.start,
            ].join('|'),
          );
          WidgetsBinding.instance.addPostFrameCallback((_) => report(sky));
        }
        if (playing != null) {
          // The drive lands with the game's summary, after the state.
          return ListenableBuilder(
            listenable: feed!.liveSummaries,
            builder: (context, _) => _live(
            context,
            sky: sky,
            state: playing,
            caption: caption,
            extent: extent,
            scale: scale,
            start: ink,
            end: SceneText.carrierInk(right.sky),
            night: shown.night || shown.scene == HorizonScene.night,
            indoors: shown.scene == HorizonScene.dome,
            haze: at(.5).bandEnd,
            surface: switch (shown.scene) {
              HorizonScene.rain => LiveSurface.wet,
              HorizonScene.snow => LiveSurface.snow,
              _ => LiveSurface.dry,
            },
            falling:
                shown.scene == HorizonScene.rain ||
                    shown.scene == HorizonScene.snow
                ? IgnorePointer(
                    child: ExcludeSemantics(
                      child: SceneMotion(
                        enabled:
                            arrival.loops > 0 && WeatherMotion(shown).active,
                        minimumHeight: WeatherSceneLayout.loopsFloor * scale,
                        builder: (context, clock) => CustomPaint(
                          painter: _SkyPainter(
                            shown,
                            palette,
                            seed: _sceneSeed(bundle.member.gameId),
                            settled: true,
                            clock: clock,
                            mobile: true,
                            falling: true,
                            marksFloor: 1,
                            // Clear of the clock and the weather's words.
                            clearZone: Rect.fromLTWH(
                              0,
                              0,
                              bounds.maxWidth,
                              (QuantlayHeroHeaderTheme.bleedHead + 64) * scale,
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                : null,
          ),
          );
        }
        return _bleed(
          context,
          sky: sky,
          caption: caption,
          extent: extent,
          scale: scale,
          start: ink,
          end: SceneText.carrierInk(right.sky),
          ground: left.sky,
          quiet: quiet(left, ink),
          inkAt: (x) => SceneText.carrierInk(at(x).bandEnd),
          wet: dark ? const Color(0xff9bd4cf) : const Color(0xff2f6f7a),
        );
      }
      final words = Positioned(
        left: 16,
        top: (quartered ? 12 : 14) * scale,
        right: 16,
        child: QArrivalReveal(
          progress: arrival.identity,
          rise: arrival.rise,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              if (caption.temperature ?? caption.headline case final large?)
                Text(
                  large,
                  key: ValueKey(
                    caption.temperature == null
                        ? 'card-scene-headline'
                        : 'card-scene-temperature',
                  ),
                  style: mono.copyWith(
                    fontSize: quartered ? 30 : 34,
                    height: 1,
                    color: ink,
                  ),
                ),
              Text(
                caption.conditions,
                key: const ValueKey('card-scene-conditions'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: type.metadata.copyWith(
                  letterSpacing: .6,
                  height: 1.3,
                  color: quiet(left, ink),
                ),
              ),
            ],
          ),
        ),
      );
      // With the quarters along the foot, the place moves to the top right,
      // where a turning forecast's badge sits instead of it.
      final place =
          caption.place.isEmpty || (quartered && caption.change != null)
          ? null
          : Positioned(
              right: quartered ? 14 : 12,
              top: quartered ? 16 * scale : null,
              bottom: quartered ? null : 8,
              left: clearLeft * scale,
              child: Text(
                caption.place,
                key: const ValueKey('card-scene-place'),
                textAlign: TextAlign.end,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: type.metadata.copyWith(
                  fontSize: 9,
                  letterSpacing: 1.2,
                  color: quiet(right, SceneText.carrierInk(right.bandEnd)),
                ),
              ),
            );
      final badgeInk = dark ? const Color(0xfff2eee8) : QuantlayColors.carbon;
      final badge = caption.change == null
          ? null
          : Positioned(
              right: 14,
              top: 14 * scale,
              left: clearLeft * scale,
              child: Align(
                alignment: Alignment.topRight,
                child: Container(
                  key: const ValueKey('card-scene-change'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: dark
                        ? const Color(0x99242524)
                        : const Color(0xd9f6f2ec),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    caption.change!,
                    maxLines: 2,
                    textAlign: TextAlign.end,
                    style: type.metadata.copyWith(
                      fontSize: 10,
                      letterSpacing: .6,
                      fontWeight: FontWeight.w600,
                      color: badgeInk,
                    ),
                  ),
                ),
              ),
            );
      final quarters = !quartered
          ? null
          : Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: stripExtent,
              child: ClipRect(
                child: BackdropFilter(
                  filter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                  child: ColoredBox(
                    key: const ValueKey('card-scene-quarters'),
                    color: dark
                        ? const Color(0x73111211)
                        : const Color(0x99f6f2ec),
                    child: Row(
                      children: [
                        // Set apart by space, never rules (owner
                        // 2026-10-17, the polish pass).
                        for (final q in caption.quarters)
                          Expanded(
                            child: Center(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(text: '${q.label} '),
                                    TextSpan(
                                      text: q.temperature ?? '—',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w600,
                                        color: badgeInk,
                                      ),
                                    ),
                                    if (q.wet)
                                      WidgetSpan(
                                        alignment: PlaceholderAlignment.middle,
                                        child: Padding(
                                          padding: const EdgeInsets.only(
                                            left: 4,
                                          ),
                                          child: Icon(
                                            q.snow
                                                ? Icons.ac_unit
                                                : Icons.umbrella_outlined,
                                            size: 11 * scale,
                                            color: dark
                                                ? const Color(0xff9bd4cf)
                                                : const Color(0xff2f6f7a),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                semanticsLabel:
                                    '${q.label}: ${q.temperature ?? 'no temperature'}'
                                    '${q.wet ? ', wet' : ''}',
                                style: type.metadata.copyWith(
                                  fontSize: 10,
                                  letterSpacing: .6,
                                  color: q.wet
                                      ? (dark
                                            ? const Color(0xff9bd4cf)
                                            : const Color(0xff2f6f7a))
                                      : (dark
                                            ? const Color(0xffc8c5d0)
                                            : const Color(0xff25434a)),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
      return Semantics(
        container: true,
        label: [
          'Kickoff weather',
          ?(caption.temperature ?? caption.headline),
          caption.conditions.toLowerCase(),
          ?caption.change?.toLowerCase(),
          if (caption.place.isNotEmpty) caption.place,
        ].join(', '),
        child: ExcludeSemantics(
          excluding: !quartered,
          child: SizedBox(
            key: frame.bandKey,
            height: extent,
            child: Stack(children: [sky, words, ?place, ?badge, ?quarters]),
          ),
        ),
      );
    },
  );

  /// The full-bleed scene's words over its sky: the page's row at its head,
  /// where and when, the temperature, the conditions (and a turn, when the
  /// forecast has one), the quarters' timeline at its foot.
  Widget _bleed(
    BuildContext context, {
    required Widget sky,
    required SceneCaption caption,
    required double extent,
    required double scale,
    required Color start,
    required Color end,
    required Color ground,
    required Color quiet,
    required Color Function(double x) inkAt,
    required Color wet,
  }) {
    final type = context.qlType;
    final hero = context.qlHeroHeader;
    final line = type[hero.placeRole].copyWith(color: quiet);
    final networks = gameNetworks(
      QuantlayLiveScope.maybeOf(context),
      bundle.member.gameId,
    );
    final conditions = [caption.conditions, ?caption.change].join(' · ');
    final words = Semantics(
      container: true,
      label: [
        'Kickoff weather',
        ?(caption.temperature ?? caption.headline),
        caption.conditions.toLowerCase(),
        ?caption.change?.toLowerCase(),
        if (caption.place.isNotEmpty) caption.place,
        for (final q in caption.quarters)
          '${q.label}: ${q.temperature ?? 'no temperature'}'
              '${q.wet ? ', wet' : ''}',
      ].join(', '),
      child: ExcludeSemantics(
        child: QArrivalReveal(
          progress: frame.arrival.identity,
          rise: frame.arrival.rise,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Where and when, and where it airs: the broadcaster's own
              // logo (owner 2026-10-17: "add the network … it can be the
              // logo"), its word where ESPN serves none.
              if (caption.place.isNotEmpty || networks.isNotEmpty)
                Row(
                  spacing: 10,
                  children: [
                    if (caption.place.isNotEmpty)
                      Flexible(
                        child: Text(
                          caption.place,
                          key: const ValueKey('card-scene-place'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: line,
                        ),
                      ),
                    if (networks.isNotEmpty)
                      NetworkMark(
                        key: const ValueKey('card-scene-network'),
                        networks: networks,
                        ink: start,
                        ground: ground,
                        logo: true,
                        height: 20 * scale,
                        alignment: Alignment.centerLeft,
                      ),
                  ],
                ),
              // The kickoff's temperature, or under a closed roof the word
              // for where the game is played, in the same large figure.
              if (caption.temperature ?? caption.headline case final large?)
                Text(
                  large,
                  key: ValueKey(
                    caption.temperature == null
                        ? 'card-scene-headline'
                        : 'card-scene-temperature',
                  ),
                  maxLines: 1,
                  style: type[QTypeRole.sceneTemperature].copyWith(
                    color: start,
                  ),
                ),
              Text(
                conditions,
                key: const ValueKey('card-scene-conditions'),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: line,
              ),
            ],
          ),
        ),
      ),
    );
    return SizedBox(
      key: frame.bandKey,
      height: extent,
      // Edge to edge, its words on the page's own column (on a phone, the
      // phone's margin; wider, where the page below reads).
      child: LayoutBuilder(
        builder: (context, box) {
          final edge = QPageFrame.edge(context, box.maxWidth);
          return Stack(
        children: [
          sky,
          ?_head(context, scale, start, end, edge),
          Positioned(
            top: QuantlayHeroHeaderTheme.bleedHead * scale,
            left: edge,
            right: edge,
            child: words,
          ),
          if (caption.quarters.isNotEmpty)
            Positioned(
              left: edge - QCompact.margin / 2,
              right: edge - QCompact.margin / 2,
              bottom: 10 * scale,
              height: QuantlayHeroHeaderTheme.bleedTimeline * scale,
              child: ExcludeSemantics(
                child: _SceneTimeline(
                  key: const ValueKey('card-scene-timeline'),
                  ticks: [
                    for (final q in caption.quarters)
                      _Tick(q.label, q.temperature ?? '—', wet: q.wet),
                  ],
                  inkAt: inkAt,
                  wet: wet,
                ),
              ),
            ),
        ],
          );
        },
      ),
    );
  }

  /// A bleeding scene's head: the page's own row on its sky, on the page's
  /// column ([edge] in from the scene's sides); the help keeps its own target
  /// at the end.
  Widget? _head(
    BuildContext context,
    double scale,
    Color start,
    Color end,
    double edge,
  ) =>
      switch (head) {
        final build? => Positioned(
          top: 0,
          left: edge,
          right: edge - QCompact.margin / 2,
          height: QuantlayHeroHeaderTheme.bleedHead * scale,
          child: build(context, start, end),
        ),
        null => null,
      };

  /// A game in play's scene (owner 2026-10-17, the live scene's specs:
  /// "denote home team and whatever else info is useful … for live state"):
  /// under the page's row, the game's clock and where it airs, then the
  /// weather now; below them the field under the sky, each end zone in its
  /// team's colour, the ball where it lies with its drive, and the down and
  /// distance over it, its team's colour marking whose ball it is. The
  /// score is the split's beneath.
  Widget _live(
    BuildContext context, {
    required Widget sky,
    required LiveGameState state,
    required SceneCaption caption,
    required double extent,
    required double scale,
    required Color start,
    required Color end,
    required bool night,
    required bool indoors,
    required Color haze,
    required LiveSurface surface,
    Widget? falling,
  }) {
    final feed = QuantlayLiveScope.maybeOf(context);
    final id = bundle.member.gameId;
    final networks = gameNetworks(feed, id);
    final away = bundle.awayCode, home = bundle.homeCode;
    // At the half no one has the ball: the field waits, empty.
    final offense = state.phase == LivePhase.halftime
        ? null
        : possessionTeam(state.possession, home: home, away: away);
    // The drive is the game's summary's: the scene asks for it itself
    // rather than waiting on the Live tab to.
    feed?.liveSummaries.want(state);
    final drive = feed?.liveSummaries.summaryOf(id)?.state.drive;
    final fields = GameCardPigment.pair(away, home);
    final clock = livePeriodWords(
      phase: state.phase,
      period: state.period,
      clockSeconds: state.clockSeconds,
    ).toUpperCase();
    final weather = [?caption.temperature, caption.conditions].join(' ');
    final downs = offense == null
        ? null
        : downWords(
            down: state.down,
            toGo: state.toGo,
            yardline100: state.yardline100,
            offense: offense,
            defense: offense == home ? away : home,
          );
    final (distance, spot) = switch (downs?.split(' at ')) {
      [final distance, final spot] => (distance, spot),
      [final distance] => (distance, null),
      _ => (null, null),
    };
    final driven = [
      if (drive?.plays case final plays?) '$plays ${plays == 1 ? 'play' : 'plays'}',
      if (drive?.yards case final yards?) '$yards yds',
    ];
    // The video boards (owner 2026-10-21: "shows the leader stats in the
    // background so there is useful information shown in the hero"): the
    // game where it stands in the middle, each side's leaders either side,
    // turning through passing, rushing and receiving.
    return EspnGameSheetBuilder(
      gameId: id,
      builder: (context, sheet) {
        final leaders = sheet?.leaders ?? const <EspnLeader>[];
        List<LiveBoardPage> side(String code, bool isHome) {
          final team = isHome ? fields.home : fields.away;
          return [
            for (final leader in leaders)
              if ((isHome ? leader.home : leader.away) case final line?)
                LiveBoardPage(
                  eyebrow: '$code · ${leader.label.toUpperCase()}',
                  title: _boardName(line.name),
                  line: _boardLine(line.line),
                  accent: Color.lerp(team.field, const Color(0xfff3efe6), .5),
                ),
          ];
        }

        final visitors = side(away, false), hosts = side(home, true);
        final now = [
          LiveBoardPage(
            live: true,
            eyebrow: 'LIVE · $clock',
            title: (distance ?? clock).toUpperCase(),
            line: [?spot, weather].join(' · ').toUpperCase(),
          ),
          if (offense != null && driven.isNotEmpty)
            LiveBoardPage(
              live: true,
              eyebrow: '$offense DRIVE',
              title: driven.join(' · ').toUpperCase(),
              line: networks.isEmpty ? null : 'ON ${networks.join(' · ')}',
            ),
        ];
        return Semantics(
          container: true,
          label: [
            'Game in play',
            'live, ${clock.toLowerCase()}',
            ?downs,
            if (driven.isNotEmpty) '$offense drive, ${driven.join(', ')}',
            weather.toLowerCase(),
            for (final leader in leaders)
              for (final (code, line) in [(away, leader.away), (home, leader.home)])
                if (line != null) '$code ${leader.label.toLowerCase()} leader ${line.name}, ${line.line}',
          ].join(', '),
          child: ExcludeSemantics(
            child: SizedBox(
              key: frame.bandKey,
              height: extent,
              child: LayoutBuilder(
                builder: (context, box) => Stack(
                children: [
                  sky,
                  ?_head(
                    context,
                    scale,
                    start,
                    end,
                    QPageFrame.edge(context, box.maxWidth),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: extent - QuantlayHeroHeaderTheme.bleedHead * scale,
                    child: LiveField(
                      spot: LiveSpot(
                        away: away,
                        home: home,
                        offense: offense,
                        yardline100: state.yardline100,
                        toGo: state.toGo,
                        driveYards: drive?.yards,
                      ),
                      boards: [visitors, now, hosts],
                      down: offense == null ? null : state.down,
                      night: night,
                      indoors: indoors,
                      surface: surface,
                      haze: haze,
                    ),
                  ),
                  // What falls on the game falls on its stadium too.
                  if (falling != null) Positioned.fill(child: falling),
                ],
              ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// A leader as a board names them: "Patrick Mahomes" is "P. MAHOMES".
  static String _boardName(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length < 2) return name.toUpperCase();
    return '${parts.first[0]}. ${parts.sublist(1).join(' ')}'.toUpperCase();
  }

  /// A leader's line as a board shows it: "22/31, 268 YDS, 2 TD, 1 INT" is
  /// "22/31 · 268 YDS · 2 TD".
  static String _boardLine(String line) => line
      .split(',')
      .map((part) => part.trim())
      .where((part) => part.isNotEmpty)
      .take(3)
      .join(' · ')
      .toUpperCase();
}

/// One mark on a scene's timeline: its label over its dot, its value under
/// it. A [wet] mark's dot takes the rain's ink.
@immutable
class _Tick {
  const _Tick(this.label, this.value, {this.wet = false});
  final String label, value;
  final bool wet;
}

/// A scene's timeline along its foot: a game's four quarters (owner
/// 2026-10-17's mock), each mark's label over its dot on one line, its value
/// beneath. The line is the clock, a data graphic, not a divider.
class _SceneTimeline extends StatelessWidget {
  const _SceneTimeline({
    super.key,
    required this.ticks,
    required this.inkAt,
    required this.wet,
  });
  final List<_Tick> ticks;
  final Color Function(double x) inkAt;
  final Color wet;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final n = ticks.length;
    return Row(
      children: [
        for (final (i, tick) in ticks.indexed)
          Expanded(
            child: Builder(
              builder: (context) {
                final full = inkAt((i + .5) / n);
                final ink = full;
                final clock = full.withValues(alpha: .4);
                Widget half(bool shown) => Expanded(
                  child: shown
                      ? SizedBox(height: 1, child: ColoredBox(color: clock))
                      : const SizedBox.shrink(),
                );
                return Column(
                  key: ValueKey('scene-tick-$i'),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      tick.label,
                      maxLines: 1,
                      style: type[QTypeRole.sceneDate].copyWith(color: ink),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      height: 8,
                      child: Row(
                        children: [
                          half(i > 0),
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: tick.wet ? wet : ink,
                            ),
                          ),
                          half(i < n - 1),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      tick.value,
                      maxLines: 1,
                      style: type.score.copyWith(color: ink),
                    ),
                  ],
                );
              },
            ),
          ),
      ],
    );
  }
}

/// A cloud drawn once (owner 2026-10-21: clouds with a shape, not blurs):
/// puffs heaped on a flat base, tallest in the middle, lit from above and
/// shaded beneath, soft at the edge. Each is rendered into an image the
/// first time it is asked for and kept, so a drifting sky moves pictures
/// rather than blurring shapes every frame. A [deck] is a long low bank.
class _CloudArt {
  _CloudArt._(this.image, this.width, this.height);
  final ui.Image image;
  final double width, height;

  static final _held = <int, _CloudArt>{};

  /// How sharply a cloud is kept, against the screen it lands on.
  static const _density = 2.0;

  static _CloudArt of({
    required int seed,
    required double width,
    required Color lit,
    required Color shade,
    bool deck = false,
  }) {
    final size = (width / 8).round() * 8.0;
    final key = Object.hash(seed, size, lit, shade, deck);
    final held = _held.remove(key);
    if (held != null) return _held[key] = held;
    final art = _draw(seed, size, lit, shade, deck);
    _held[key] = art;
    while (_held.length > 40) {
      _held.remove(_held.keys.first)!.image.dispose();
    }
    return art;
  }

  static _CloudArt _draw(int seed, double width, Color lit, Color shade, bool deck) {
    final rng = math.Random(seed);
    final tall = width * (deck ? .22 : .46);
    final pad = width * (deck ? .12 : .08);
    final base = tall * .86;
    final shape = Path();
    final puffAt = <Rect>[];
    final puffs = deck ? 11 : 6 + rng.nextInt(3);
    for (var i = 0; i < puffs; i++) {
      final t = i / (puffs - 1);
      final bell = deck ? .7 + .3 * rng.nextDouble() : math.sin(math.pi * (.1 + .8 * t));
      final r = tall * (deck ? .3 : .17 + .3 * bell) * (.85 + .3 * rng.nextDouble());
      final cx = width * (.07 + .86 * t) + (rng.nextDouble() - .5) * width * .04;
      final puff = Rect.fromCircle(center: Offset(cx, base - r * (.5 + .35 * rng.nextDouble())), radius: r);
      shape.addOval(puff);
      puffAt.add(puff);
    }
    if (!deck) {
      // The crown: a few smaller puffs riding the middle.
      for (var i = 0; i < 3; i++) {
        final cx = width * (.32 + .36 * rng.nextDouble());
        final r = tall * (.18 + .12 * rng.nextDouble());
        final puff = Rect.fromCircle(center: Offset(cx, base - tall * (.48 + .2 * rng.nextDouble())), radius: r);
        shape.addOval(puff);
        puffAt.add(puff);
      }
    }
    shape.addRect(Rect.fromLTRB(width * .1, base - tall * .28, width * .9, base));
    final bounds = Rect.fromLTRB(0, 0, width, base);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(_density)
      ..translate(pad, pad);
    canvas.drawPath(
      shape,
      Paint()
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, width * (deck ? .045 : .009))
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [lit, Color.lerp(lit, shade, .3)!, shade],
          stops: const [0, .55, 1],
        ).createShader(bounds),
    );
    if (!deck) {
      // Each puff catches the light on its own crown: the heaped look of a
      // cumulus, rather than one flat shape.
      canvas
        ..save()
        ..clipPath(shape);
      for (final puff in puffAt) {
        final glow = puff.inflate(puff.width * .1);
        canvas.drawOval(
          glow,
          Paint()
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, puff.width * .12)
            ..shader = RadialGradient(
              center: const Alignment(-.3, -.55),
              radius: .6,
              colors: [
                Color.lerp(lit, const Color(0xffffffff), .4)!.withValues(alpha: .22),
                lit.withValues(alpha: 0),
              ],
            ).createShader(glow),
        );
      }
      canvas.restore();
    }
    final picture = recorder.endRecording();
    final w = width + pad * 2, h = tall + pad * 2;
    final image = picture.toImageSync((w * _density).ceil(), (h * _density).ceil());
    picture.dispose();
    return _CloudArt._(image, w, h);
  }

  void paint(Canvas canvas, Offset at, double opacity) {
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      at & Size(width, height),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = const Color(0xffffffff).withValues(alpha: opacity),
    );
  }
}
