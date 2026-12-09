import 'package:flutter/services.dart';

import '../explorer/explorer_bundle.dart';
import '../live/live_feed.dart';
import 'game_horizon.dart';
import 'game_weather_source.dart';
import 'scene_caption.dart';
import 'venue.dart';

/// The order a turning hero shows its games in (owner 2026-10-05: "try not
/// to show the same scene more than twice, and the first card should not
/// be a roof closed one, it loses colour; it can be in there, just not
/// first"): at most [most] games of one scene, and a game with a sky of its
/// own first. The landing's turning card and its turning scene both keep
/// to it.
abstract final class SceneTurns {
  /// The same scene at most this many times in one turning.
  static const most = 2;

  /// A scene with no sky of its own: a closed roof, or no weather to draw.
  static bool colourless(HorizonScene? scene) =>
      scene == HorizonScene.dome || scene == HorizonScene.neutral;

  /// What is known before any weather is read: a fixed roof is closed.
  static HorizonScene? known(GameIdentity game) =>
      Venues.of(game.home)?.roof == VenueRoof.fixed ? HorizonScene.dome : null;

  /// [game]'s scene at kickoff, as its header draws it: the venue, the
  /// kickoff on the feed's clock and the reading the header reads (each
  /// cached where the header's own lookup finds it).
  static Future<HorizonScene> of(
    GameIdentity game,
    AssetBundle assets,
    LiveFeedRepository? feed,
  ) async => (await horizon(game, assets, feed)).scene;

  /// [game]'s weather at kickoff, as its header draws it.
  static Future<GameHorizon> horizon(
    GameIdentity game,
    AssetBundle assets,
    LiveFeedRepository? feed,
  ) async {
    final venue = await GameWeatherSource.venueFor(assets, game);
    final at = GameWeatherSource.kickoffFor(game, feed);
    final reading = await GameWeatherSource.load(assets, game, at, feed: feed);
    return GameHorizon.forGame(
      game,
      kickoff: at,
      reading: reading,
      venue: venue,
    );
  }

  /// How much of a picture [weather] paints, lower first, for a game the
  /// site shows off (owner 2026-10-06: the demo "always a game with a scene
  /// that paints a nice picture"): a forecast that turns during the game,
  /// with its quarter strip, then weather falling, a night sky, a clear
  /// one, then the rest. A roof or no weather paints none: null.
  static int? picture(GameHorizon weather) {
    if (colourless(weather.scene)) return null;
    final turns = SceneCaption.of(weather).changes ? 0 : 10;
    return turns +
        switch (weather.scene) {
          HorizonScene.rain || HorizonScene.snow => 1,
          HorizonScene.night => 2,
          HorizonScene.clear => 3,
          HorizonScene.fog || HorizonScene.wind => 4,
          _ => 5,
        };
  }

  /// [items] without a closed roof or a roof not known to be open (no sky
  /// to paint: owner 2026-10-06, "remove closed roofs and roof
  /// undetermined"); a game whose scene is not read yet stays until it is.
  /// With no sky among them at all, they stand as they are.
  static List<T> skies<T>(List<T> items, HorizonScene? Function(T) scene) {
    final kept = [
      for (final item in items)
        if (!colourless(scene(item))) item,
    ];
    return kept.isEmpty ? items : kept;
  }

  /// [items] in turning order: each scene ([scene], null while not known)
  /// kept at most [most] times, in the order given, then the first with a
  /// sky of its own brought to the front. A game left out of the front
  /// keeps its place after it.
  static List<T> order<T>(List<T> items, HorizonScene? Function(T) scene) {
    final counts = <HorizonScene, int>{};
    final kept = <T>[];
    for (final item in items) {
      final s = scene(item);
      if (s != null) {
        final n = counts[s] ?? 0;
        if (n >= most) continue;
        counts[s] = n + 1;
      }
      kept.add(item);
    }
    final lead = kept.indexWhere((i) => !colourless(scene(i)));
    if (lead > 0) kept.insert(0, kept.removeAt(lead));
    return kept;
  }
}
