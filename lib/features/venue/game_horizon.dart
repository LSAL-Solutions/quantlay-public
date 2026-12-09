import 'package:flutter/material.dart';

import '../../model/game_clock.dart';
import '../explorer/explorer_bundle.dart';
import '../state/conditions_words.dart';
import 'game_conditions.dart';
import 'kickoff_weather.dart';
import 'game_weather_source.dart';
import '../live/live_feed.dart';
import 'venue.dart';

/// Eight scene treatments and the quiet fallback for an unbound reading.
enum HorizonScene {
  neutral,
  clear,
  overcast,
  rain,
  snow,
  night,
  wind,
  dome,
  fog,
}

@immutable
class GameHorizon {
  const GameHorizon(
    this.scene, {
    this.venue,
    this.reading,
    this.night = false,
    this.kickoff,
    this.loading = false,
    this.sky,
    this.period,
    this.roofUnconfirmed = false,
  });
  final HorizonScene scene;
  final HorizonScene? sky;
  final Venue? venue;
  final KickoffWeather? reading;
  final bool night, loading;
  final DateTime? kickoff;

  /// The weather outside a retractable roof no source has called open or
  /// closed ([outside]): a scene draws it beyond the roof's open frame and
  /// says whose weather it is.
  final bool roofUnconfirmed;

  /// Nothing to draw in the sky: an indoor game, or one whose kickoff
  /// weather could not be found. Its header rests at the indoor height,
  /// holding its identity, venue, kickoff and conditions and no empty sky.
  bool get skyless =>
      scene == HorizonScene.dome || (reading == null && !loading);
  final HorizonPeriod? period;
  Map get measurements =>
      period?.measurements ?? reading?.payload['current'] as Map? ?? const {};

  /// Stands for "the home club's venue" when a caller has not resolved where
  /// the game is played; an explicit null is a stadium no table knows.
  static const _homeVenue = Venue(
    stadium: '',
    city: '',
    timeZone: 'UTC',
    lat: 0,
    lng: 0,
    roof: VenueRoof.open,
  );

  factory GameHorizon.forGame(
    GameIdentity bundle, {
    KickoffWeather? reading,
    DateTime? kickoff,
    bool loading = false,
    Venue? venue = _homeVenue,
  }) {
    venue = identical(venue, _homeVenue) ? Venues.of(bundle.home) : venue;
    final bound =
        venue != null &&
            reading?.matches(bundle, venue.stadium) == true &&
            (kickoff == null || reading!.covers(kickoff))
        ? reading
        : null;
    if (venue?.roof == VenueRoof.fixed ||
        bound?.roofStatus == KickoffRoofStatus.closed) {
      return GameHorizon(
        HorizonScene.dome,
        venue: venue,
        reading: bound,
        kickoff: kickoff,
        loading: loading,
      );
    }
    if (bound == null ||
        (venue?.roof == VenueRoof.retractable &&
            bound.roofStatus != KickoffRoofStatus.open)) {
      return GameHorizon(
        HorizonScene.neutral,
        venue: venue,
        reading: bound,
        kickoff: kickoff,
        loading: loading,
      );
    }
    return _read(bound, venue: venue, kickoff: kickoff, loading: loading);
  }

  /// The reading's own sky at kickoff, whatever roof the venue has.
  static GameHorizon _read(
    KickoffWeather reading, {
    Venue? venue,
    DateTime? kickoff,
    bool loading = false,
    bool roofUnconfirmed = false,
  }) {
    final payload = reading.payload;
    final (scene, night) = classify(
      payload['current'] as Map,
      isDay: payload['time']?['isDay'],
      units: payload['units']?['wind'],
    );
    return GameHorizon(
      scene,
      sky: classify({
        'conditionCode': payload['current']['conditionCode'],
      }, isDay: payload['time']?['isDay']).$1,
      venue: venue,
      reading: reading,
      night: night,
      kickoff: kickoff,
      loading: loading,
      roofUnconfirmed: roofUnconfirmed,
    );
  }

  /// The weather outside a retractable roof no source has called open or
  /// closed, as a scene draws it (owner 2026-10-17: the unconfirmed roof
  /// read as the closed roof's scene): the reading's own sky, temperature
  /// and quarters, beyond the roof's open frame. Null for any other game.
  /// What sums a game's weather up (the week's notes, the landing's turns)
  /// keeps the neutral scene: nothing out there is loud.
  GameHorizon? get outside {
    final bound = reading;
    if (scene != HorizonScene.neutral ||
        bound == null ||
        venue?.roof != VenueRoof.retractable) {
      return null;
    }
    final drawn = _read(
      bound,
      venue: venue,
      kickoff: kickoff,
      loading: loading,
      roofUnconfirmed: true,
    );
    return drawn.scene == HorizonScene.neutral ? null : drawn;
  }

  static (HorizonScene, bool) classify(
    Map current, {
    Object? isDay,
    Object? units,
  }) {
    final code = current['conditionCode'];
    final night = isDay == false;
    final wind = current['windGust'] ?? current['windSpeed'];
    final mph = wind is num && wind.isFinite && wind >= 0
        ? switch (units) {
            'mph' => wind.toDouble(),
            'km/h' || 'kph' => wind / 1.609344,
            'm/s' => wind * 2.2369362921,
            _ => null,
          }
        : null;
    // Precipitation wins over wind and daylight. Wind needs declared units;
    // missing roof status, daylight or weather is never inferred from the clock.
    final scene = switch (code) {
      'drizzle' ||
      'rain' ||
      'heavy-rain' ||
      'thunderstorm' ||
      'sleet' ||
      'hail' => HorizonScene.rain,
      'snow' => HorizonScene.snow,
      'fog' => HorizonScene.fog,
      'windy' => HorizonScene.wind,
      _ when mph != null && mph >= 20 => HorizonScene.wind,
      _ when night => HorizonScene.night,
      'clear' => HorizonScene.clear,
      'partly-cloudy' || 'cloudy' || 'overcast' => HorizonScene.overcast,
      _ => HorizonScene.neutral,
    };
    return (scene, night);
  }

  /// Exact source intervals for the four-hour game window. The timeline merges
  /// equal skies after retaining their measured weather drivers.
  List<HorizonPeriod> get periods {
    final rows = reading?.payload['gameWindow'];
    if (rows is! List ||
        rows.isEmpty ||
        scene == HorizonScene.dome ||
        (venue?.roof == VenueRoof.retractable &&
            reading?.roofStatus != KickoffRoofStatus.open &&
            !roofUnconfirmed)) {
      return const [];
    }
    final result = <HorizonPeriod>[];
    final start = kickoff ?? reading?.kickoffAt;
    if (start == null) return const [];
    var cursor = start;
    final end = start.add(const Duration(hours: 4));
    for (final row in rows) {
      if (row is! Map) return const [];
      final a = DateTime.tryParse(row['start']?.toString() ?? '');
      final b = DateTime.tryParse(row['end']?.toString() ?? '');
      if (a == null ||
          b == null ||
          a != cursor ||
          !b.isAfter(a) ||
          b.isAfter(end)) {
        return const [];
      }
      final (kind, night) = classify(
        row,
        isDay: row['isDay'],
        units: reading?.payload['units']?['wind'],
      );
      if (kind == HorizonScene.neutral) return const [];
      final sky = classify({
        'conditionCode': row['conditionCode'],
      }, isDay: row['isDay']).$1;
      result.add(
        HorizonPeriod(
          a,
          b,
          kind,
          night,
          sky: sky,
          measurements: Map<String, dynamic>.from(row),
        ),
      );
      cursor = b;
    }
    return cursor == end ? List.unmodifiable(result) : const [];
  }

  /// The sky at kickoff, as the scene draws it: the game window's first
  /// period with its own daylight and conditions, or the whole reading where
  /// the forecast has no window. The reading's own daylight flag says whether
  /// it was day when the forecast was read, so it cannot name a night kickoff.
  GameHorizon get atKickoff {
    final first = periods.firstOrNull;
    return first == null ? this : during(first);
  }

  GameHorizon during(HorizonPeriod period) => GameHorizon(
    period.scene,
    sky: period.sky,
    venue: venue,
    reading: reading,
    night: period.night,
    kickoff: kickoff,
    period: period,
    roofUnconfirmed: roofUnconfirmed,
  );

  /// Whether the weather holds across the game, in one sentence: the same
  /// line wherever the conditions are printed (game_conditions.dart).
  ConditionsLine get conditionsLine => ConditionsLine.of(this);
  String get conditions => conditionsLine.text;

  String? get kickoffLabel {
    final at = kickoff ?? reading?.kickoffAt ?? reading?.validAt;
    if (at == null || venue == null) return null;
    return GameClock.readerLabel(at);
  }
}

@immutable
class HorizonPeriod {
  const HorizonPeriod(
    this.start,
    this.end,
    this.scene,
    this.night, {
    this.sky,
    this.measurements = const {},
  });
  final Map<String, dynamic> measurements;
  final DateTime start, end;
  final HorizonScene scene;
  final HorizonScene? sky;
  final bool night;
  double get share =>
      end.difference(start).inSeconds / const Duration(hours: 4).inSeconds;
  String get label => switch (scene) {
    HorizonScene.clear => 'Clear',
    HorizonScene.overcast => night ? 'Night cloud' : 'Cloud',
    HorizonScene.rain => night ? 'Night rain' : 'Rain',
    HorizonScene.snow => night ? 'Night snow' : 'Snow',
    HorizonScene.fog => night ? 'Night fog' : 'Fog',
    HorizonScene.wind => night ? 'Night wind' : 'Wind',
    HorizonScene.night => 'Night',
    HorizonScene.dome => ConditionsWords.indoors,
    HorizonScene.neutral => 'Unavailable',
  };
}

/// One schedule-aware weather binding for every page that shows this game.
class GameWeatherBuilder extends StatefulWidget {
  const GameWeatherBuilder({
    super.key,
    required this.bundle,
    required this.assets,
    required this.builder,
    this.onContentChanged,
    this.scene = false,
  });
  final GameIdentity bundle;
  final AssetBundle assets;
  final Widget Function(BuildContext, GameHorizon) builder;

  /// The builder draws the game's scene: a retractable roof no source has
  /// called open or closed hands it the weather outside
  /// ([GameHorizon.outside]) in place of the neutral band.
  final bool scene;
  final VoidCallback? onContentChanged;
  @override
  State<GameWeatherBuilder> createState() => _GameWeatherBuilderState();
}

class _GameWeatherBuilderState extends State<GameWeatherBuilder> {
  Future<KickoffWeather?>? forecast;
  DateTime? kickoff;

  /// The last reading this game and kickoff resolved to. A fresh live
  /// reading is asked for in its place, so the scene keeps its sky until the
  /// new one lands rather than blanking to the neutral band between them.
  (Object, KickoffWeather?)? held;

  /// Where the game is played, once the schedule has said; the home club's
  /// venue stands in only until then.
  Venue? venue;
  bool placed = false;
  Object? requestKey;

  void resolve() {
    final feed = QuantlayLiveScope.maybeOf(context);
    final at = GameWeatherSource.kickoffFor(widget.bundle, feed);
    final refresh =
        (feed?.clock() ?? DateTime.now()).millisecondsSinceEpoch ~/
        const Duration(minutes: 15).inMilliseconds;
    // A new reading from the feed, a moved kickoff or a quarter hour passed
    // asks again: the weather follows the week on its own.
    final served = feed?.weatherRevision(widget.bundle.member.gameId);
    final key = (widget.bundle.snapshotKey, widget.assets, at, refresh, served);
    if (requestKey == key) return;
    requestKey = key;
    kickoff = at;
    // The game asked about, not whichever the widget shows when the answer
    // lands: a superseded request reads its own game and places nothing.
    final assets = widget.assets, bundle = widget.bundle;
    forecast = GameWeatherSource.venueFor(assets, bundle)
        .then((place) {
          if (requestKey == key) {
            venue = place;
            placed = true;
          }
          return GameWeatherSource.load(assets, bundle, at, feed: feed);
        })
        .then((reading) {
          if (mounted && requestKey == key) {
            held = (_heldKey(at), reading);
            widget.onContentChanged?.call();
          }
          return reading;
        });
  }

  Object _heldKey(DateTime? at) => (widget.bundle.snapshotKey, at);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    resolve();
  }

  @override
  void didUpdateWidget(covariant GameWeatherBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    resolve();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<KickoffWeather?>(
    future: forecast,
    builder: (context, snapshot) {
      final done = snapshot.connectionState == ConnectionState.done;
      // While a fresh reading is asked for, the same game at the same
      // kickoff keeps the reading it already had. FutureBuilder's own
      // retained data is never used: it could belong to an old game or a
      // superseded kickoff after switching games or rescheduling.
      final kept = !done && held?.$1 == _heldKey(kickoff) ? held : null;
      final weather = GameHorizon.forGame(
        widget.bundle,
        kickoff: kickoff,
        loading: !done && kept == null,
        reading: done ? snapshot.data : kept?.$2,
        venue: placed ? venue : GameHorizon._homeVenue,
      );
      return widget.builder(
        context,
        widget.scene ? weather.outside ?? weather : weather,
      );
    },
  );
}
