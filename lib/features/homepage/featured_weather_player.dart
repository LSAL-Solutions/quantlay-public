import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../model/team_media.dart';
import '../../theme/quantlay_arrival.dart';
import '../explorer/explorer_bundle.dart';
import '../venue/game_horizon.dart';
import '../venue/weather_timeline.dart';

/// A single clock for sky, pattern, and card shape. The plot is a retained child
/// so a weather transition does not rebuild the simulation on every frame.
class FeaturedWeatherPlayer extends StatefulWidget {
  const FeaturedWeatherPlayer({
    super.key,
    required this.bundle,
    required this.weather,
    required this.builder,
    this.prepareAssets = preload,
    this.child,
    this.grid = false,
  });
  final bool grid;
  final GameIdentity bundle;
  final GameHorizon weather;
  final Widget Function(BuildContext, FeaturedWeatherFrame, Widget?) builder;
  final Widget? child;
  final Future<void> Function(BuildContext, GameIdentity) prepareAssets;

  static Future<void>? _fonts;
  static Future<void> preload(
    BuildContext context,
    GameIdentity bundle,
  ) async {
    _fonts ??= Future.wait([
      for (final font in [
        ('Archivo', 'assets/fonts/Archivo.ttf'),
        ('Newsreader', 'assets/fonts/Newsreader.ttf'),
      ])
        (FontLoader(font.$1)..addFont(rootBundle.load(font.$2))).load(),
    ]);
    final media = await TeamMedia.load();
    await _fonts;
    if (!context.mounted) return;
    await Future.wait([
      for (final code in [bundle.awayCode, bundle.homeCode])
        if (media.logo(code, dark: false) case final String path)
          precacheImage(AssetImage(path), context),
    ]);
  }

  @override
  State<FeaturedWeatherPlayer> createState() => _FeaturedWeatherPlayerState();
}

class _FeaturedWeatherPlayerState extends State<FeaturedWeatherPlayer>
    with TickerProviderStateMixin {
  static final _played = <String>{};
  late final sequence = AnimationController(
    vsync: this,
    value: 1,
    animationBehavior: AnimationBehavior.preserve,
  );
  bool entrance = true;
  late final stageTransition = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(
      milliseconds: WeatherTimeline.transitionMilliseconds,
    ),
  );
  int? heldStage;
  GameHorizon? manualFrom;
  List<WeatherSceneBand>? manualBands;
  final bandKey = GlobalKey();
  ScrollableState? scrollable;
  Timer? wait;
  String? prepared;
  String? assetsFor;
  bool ready = false;
  late WeatherTimeline timeline;
  String get identity =>
      '${widget.bundle.member.gameId}|${widget.weather.kickoff ?? widget.weather.reading?.kickoffAt}';
  bool get reduced => MediaQuery.disableAnimationsOf(context);

  @override
  void initState() {
    super.initState();
    PaintingBinding.instance.systemFonts.addListener(fontsChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = Scrollable.maybeOf(context);
    if (scrollable != next) {
      scrollable?.position.removeListener(activity);
      scrollable?.position.isScrollingNotifier.removeListener(activity);
      scrollable = next;
      next?.position.addListener(activity);
      next?.position.isScrollingNotifier.addListener(activity);
    }
    prepare();
  }

  @override
  void didUpdateWidget(covariant FeaturedWeatherPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    prepare();
  }

  void prepare() {
    timeline = WeatherTimeline(widget.weather);
    if (prepared != identity) {
      prepared = identity;
      entrance = true;
      wait?.cancel();
      heldStage = null;
      manualFrom = null;
      manualBands = null;
      stageTransition.value = 1;
      sequence.value = 1;
    }
    if (heldStage != null && heldStage! >= timeline.stages.length) {
      heldStage = null;
    }
    if (assetsFor != widget.bundle.snapshotKey) {
      assetsFor = widget.bundle.snapshotKey;
      ready = false;
      final key = assetsFor;
      widget
          .prepareAssets(context, widget.bundle)
          .then((_) {
            if (!mounted || key != assetsFor) return;
            ready = true;
            arm();
          })
          .catchError((Object _) {
            // A missing optional asset must never strand the card in a reveal.
            if (!mounted || key != assetsFor) return;
            ready = true;
            settleEntrance();
          });
    }
    if (reduced) {
      wait?.cancel();
      sequence.value = stageTransition.value = 1;
      if (ready) settleEntrance();
    }
    if (!_played.contains(identity)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) arm();
      });
    }
  }

  void fontsChanged() {
    if (mounted) arm();
  }

  double get visibleFraction {
    final render = bandKey.currentContext?.findRenderObject();
    if (render is! RenderBox || !render.hasSize || render.size.isEmpty) {
      return 0;
    }
    final rect = render.localToGlobal(Offset.zero) & render.size;
    var viewport = Offset.zero & MediaQuery.sizeOf(context);
    final parent = scrollable?.context.findRenderObject();
    if (parent is RenderBox && parent.hasSize) {
      viewport = viewport.intersect(
        parent.localToGlobal(Offset.zero) & parent.size,
      );
    }
    final shown = rect.intersect(viewport);
    return shown.isEmpty
        ? 0
        : shown.width * shown.height / (rect.width * rect.height);
  }

  void settleEntrance() {
    if (!entrance || !ready) return;
    wait?.cancel();
    _played.add(identity);
    sequence.value = 1;
  }

  void activity() {
    // Reading/tapping takes priority even when the card is still in view.
    if (entrance && sequence.isAnimating) settleEntrance();
    if (!entrance && sequence.isAnimating && visibleFraction < .6) {
      sequence.value = 1;
    }
    arm();
  }

  void arm({bool replay = false}) {
    wait?.cancel();
    if (mounted && reduced) {
      settleEntrance();
      return;
    }
    if (!mounted ||
        !ready ||
        widget.weather.loading ||
        (replay && (reduced || !timeline.canAnimate)) ||
        !TickerMode.valuesOf(context).enabled ||
        sequence.isAnimating ||
        (!replay && _played.contains(identity)) ||
        (scrollable?.position.isScrollingNotifier.value ?? false)) {
      return;
    }
    wait = Timer(
      reduced ? Duration.zero : const Duration(milliseconds: 400),
      () {
        if (!mounted ||
            !ready ||
            widget.weather.loading ||
            !TickerMode.valuesOf(context).enabled ||
            visibleFraction < .6 ||
            (scrollable?.position.isScrollingNotifier.value ?? false)) {
          return;
        }
        _played.add(identity);
        entrance = !replay;
        sequence.duration = replay
            ? timeline.duration
            : QuantlayArrival(
                0,
                reduced: reduced,
                grid: widget.grid,
              ).clockDuration;
        sequence.forward(from: 0);
      },
    );
  }

  FeaturedWeatherFrame get frame => FeaturedWeatherFrame(
    weather: widget.weather,
    timeline: timeline,
    progress: entrance ? 1 : sequence.value,
    arrivalPending: pending,
    arrival: entrance
        ? QuantlayArrival(
            pending ? 0 : sequence.value,
            reduced: reduced,
            grid: widget.grid,
          )
        : QuantlayArrival.settled,
    bandKey: bandKey,
    heldStage: heldStage,
    manualFrom: manualFrom,
    manualBands: manualBands,
    manualProgress: stageTransition.value,
    selectStage: selectStage,
    replay: timeline.canAnimate && !reduced ? replay : null,
  );

  void selectStage(int index, bool toggle) {
    settleEntrance();
    if (index < 0 || index >= timeline.stages.length) return;
    final origin = frame;
    final from = origin.current;
    final fromBands = origin.visualBands;
    wait?.cancel();
    sequence.stop();
    _played.add(identity);
    setState(() {
      manualFrom = from;
      manualBands = fromBands;
      heldStage = toggle && heldStage == index ? null : index;
      sequence.value = 1;
      stageTransition.value = reduced ? 1 : 0;
    });
    if (!reduced) stageTransition.forward();
  }

  void replay() {
    setState(() {
      heldStage = null;
      manualFrom = null;
      manualBands = null;
      stageTransition.value = 1;
    });
    arm(replay: true);
  }

  @override
  void dispose() {
    wait?.cancel();
    PaintingBinding.instance.systemFonts.removeListener(fontsChanged);
    scrollable?.position.removeListener(activity);
    scrollable?.position.isScrollingNotifier.removeListener(activity);
    sequence.dispose();
    stageTransition.dispose();
    super.dispose();
  }

  bool get pending => !_played.contains(identity);

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => settleEntrance(),
    child: AnimatedBuilder(
      animation: Listenable.merge([sequence, stageTransition]),
      child: widget.child,
      builder: (context, child) => widget.builder(context, frame, child),
    ),
  );
}

class FeaturedWeatherFrame {
  const FeaturedWeatherFrame({
    required this.weather,
    required this.timeline,
    required this.progress,
    required this.bandKey,
    this.pending = false,
    this.arrivalPending = false,
    this.arrival = QuantlayArrival.settled,
    this.replay,
    this.heldStage,
    this.manualFrom,
    this.manualBands,
    this.manualProgress = 1,
    this.selectStage,
  });
  final GameHorizon weather;
  final WeatherTimeline timeline;
  final double progress;
  final bool pending, arrivalPending;
  final QuantlayArrival arrival;
  final GlobalKey bandKey;
  final VoidCallback? replay;
  final int? heldStage;
  final GameHorizon? manualFrom;
  final List<WeatherSceneBand>? manualBands;
  final double manualProgress;
  final void Function(int index, bool toggle)? selectStage;
  bool get manual => manualFrom != null && manualProgress < 1;
  bool get settled =>
      heldStage == null &&
      !manual &&
      !pending &&
      (progress >= 1 || !timeline.canAnimate);
  int get currentStage => timeline.stages.indexWhere(
    (stage) => stage.start == current.period?.start,
  );
  (int, double) get _position {
    var elapsed = progress * timeline.duration.inMilliseconds;
    final holds = timeline.holds;
    var index = 0;
    while (index < holds.length - 1 && elapsed >= holds[index]) {
      elapsed -= holds[index++];
    }
    return (index, elapsed);
  }

  // A critically damped response, normalized to land exactly at its target.
  double get mix {
    if (manual) {
      return _spring(
        manualProgress * WeatherTimeline.transitionMilliseconds / 200,
      );
    }
    if (heldStage != null) return 1;
    if (settled) return 1;
    if (settling) {
      return _spring(
        (progress * timeline.duration.inMilliseconds -
                (timeline.duration.inMilliseconds -
                    WeatherTimeline.transitionMilliseconds)) /
            200,
      );
    }
    if (_position.$1 == 0) return 1;
    final t = (_position.$2 / 200).clamp(0.0, 1.0);
    return _spring(t);
  }

  bool get settling =>
      heldStage == null &&
      (manual ||
          (!settled &&
              progress * timeline.duration.inMilliseconds >=
                  timeline.duration.inMilliseconds -
                      WeatherTimeline.transitionMilliseconds));
  static double _spring(double t) {
    t = t.clamp(0.0, 1.0);
    return (1 - (1 + 9 * t) * math.exp(-9 * t)) / (1 - 10 * math.exp(-9));
  }

  GameHorizon get previous {
    if (manual) return manualFrom!;
    if (heldStage != null) return current;
    if (settled || timeline.animation.isEmpty) return current;
    if (settling) return weather.during(timeline.animation.last.period);
    final i = _position.$1;
    return i == 0 ? current : weather.during(timeline.animation[i - 1].period);
  }

  GameHorizon get current => heldStage != null
      ? weather.during(timeline.stages[heldStage!].period)
      : settled || settling
      ? timeline.stages.isEmpty
            ? weather
            : weather.during(timeline.stages.last.period)
      : weather.during(timeline.animation[_position.$1].period);

  /// The edge and sky move first; the flat card follows 60ms later.
  double get cardMix {
    if (settled || (!manual && heldStage != null)) return 1;
    final elapsed = manual
        ? manualProgress * WeatherTimeline.transitionMilliseconds
        : settling
        ? progress * timeline.duration.inMilliseconds -
              (timeline.duration.inMilliseconds -
                  WeatherTimeline.transitionMilliseconds)
        : _position.$2;
    if (!manual && !settling && _position.$1 == 0) return 1;
    return _spring((elapsed - WeatherTimeline.edgeLeadMilliseconds) / 200);
  }

  /// Fixed forecast-time boundaries: the sky and edge share these exact
  /// fractions, including while transitioning to or holding one whole scene.
  List<WeatherSceneBand> get visualBands {
    final groups = timeline.groups;
    if (groups.isEmpty) return [WeatherSceneBand(weather: weather, share: 1)];
    final t = settled ? 1.0 : mix;
    return [
      for (final (i, group) in groups.indexed)
        WeatherSceneBand(
          weather: settled || settling
              ? weather.during(group.period(timeline.stages))
              : current,
          share: group.share(timeline.stages),
          mix: t,
          from: t >= 1
              ? null
              : manual && manualBands != null && i < manualBands!.length
              ? manualBands![i]
              : WeatherSceneBand(
                  weather: previous,
                  share: group.share(timeline.stages),
                ),
        ),
    ];
  }

  List<(GameHorizon, double)> get bands => [
    for (final band in visualBands) (band.weather, band.share),
  ];

  double get radius {
    if (manual || heldStage != null) {
      final start = previous;
      final a = WeatherStage.radiusFor(start.scene, start.night);
      final b = WeatherStage.radiusFor(current.scene, current.night);
      return a + (b - a) * mix;
    }
    if (timeline.stages.isEmpty) {
      return WeatherStage.radiusFor(weather.scene, weather.night);
    }
    if (settled || settling) return timeline.stages.last.radius;
    final i = _position.$1,
        currentRadius = timeline.animation[_position.$1].radius;
    if (i == 0) return currentRadius;
    final previousRadius = timeline.animation[i - 1].radius;
    return previousRadius + (currentRadius - previousRadius) * mix;
  }
}

/// A captured presentation can be interrupted without resetting its geometry.
/// Palette and severity resolve through the very same spring and time shares.
class WeatherSceneBand {
  const WeatherSceneBand({
    required this.weather,
    required this.share,
    this.from,
    this.mix = 1,
  });
  final GameHorizon weather;
  final double share, mix;
  final WeatherSceneBand? from;
  T value<T>(T Function(GameHorizon) read, T Function(T, T, double) blend) {
    final target = read(weather);
    return from == null || mix >= 1
        ? target
        : blend(from!.value(read, blend), target, mix);
  }
}
