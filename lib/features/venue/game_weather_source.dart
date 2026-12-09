
import 'package:flutter/services.dart';

import '../explorer/explorer_bundle.dart';
import '../live/live_feed.dart';
import 'kickoff_weather.dart';
import 'open_meteo.dart';
import 'venue.dart';
import '../../platform/main_thread_decode.dart';

/// Shared by the weekly header and the game workspace. Schedule identity comes
/// from the app's existing game feed, never from the simulation's issue date.
abstract final class GameWeatherSource {
  /// The stadium each game of the season is played at, by game, from the
  /// schedule the app ships: read once per asset bundle.
  static final _stadiums = Expando<Future<Map<String, String>>>();

  static Future<Map<String, String>> _schedule(AssetBundle assets) =>
      _stadiums[assets] ??= () async {
        try {
          // Read once here and kept as stadiums; the asset cache need not
          // keep the schedule's text beside them.
          final j = decodeJson(
            await assets.loadString(
              'assets/explorer/schedule.json',
              cache: false,
            ),
          );
          final games = j is Map ? j['games'] : j;
          final stadiums = <String, String>{
            for (final g in games as List)
              if (g is Map && g['gameId'] is String && g['stadium'] is String)
                g['gameId'] as String: g['stadium'] as String,
          };
          return stadiums;
        } catch (_) {
          return const <String, String>{};
        }
      }();

  /// The stadiums the week the page shows names (the backend's games), by game: read before the shipped schedule.
  static final _published = <String, String>{};
  static void learnStadiums(Map<String, String> stadiums) => _published.addAll(stadiums);

  /// Where [bundle] is played (see [Venues.at]): a neutral site abroad reads
  /// its own weather and its own clock, never the home club's.
  static Future<Venue?> venueFor(AssetBundle assets, GameIdentity bundle) async => Venues.at(
    _published[bundle.member.gameId] ?? (await _schedule(assets))[bundle.member.gameId],
    bundle.home,
  );

  static DateTime? kickoffFor(GameIdentity bundle, LiveFeedRepository? feed) {
    if (feed == null || feed.preview) return bundle.member.kickoff;
    final matches = feed.scores.where(
      (s) =>
          s.gameId == bundle.member.gameId &&
          s.season == bundle.member.season &&
          s.away == bundle.awayCode &&
          s.home == bundle.homeCode &&
          s.resultDetails?['week'] == bundle.member.week &&
          s.resultDetails?['season'] == bundle.member.season &&
          s.resultDetails?['home'] == bundle.homeCode &&
          s.resultDetails?['away'] == bundle.awayCode,
    );
    if (matches.isEmpty) return bundle.member.kickoff;
    if (matches.length != 1 || matches.single.phase == GamePhase.postponed) {
      return null;
    }
    final raw = matches.single.resultDetails?['kickoff'];
    if (raw is! String || !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(raw)) {
      return null;
    }
    return DateTime.tryParse(raw)?.toUtc();
  }

  static Future<KickoffWeather?> load(
    AssetBundle assets,
    GameIdentity bundle,
    DateTime? kickoff, {
    LiveFeedRepository? feed,
  }) async {
    final venue = await venueFor(assets, bundle);
    if (venue == null || kickoff == null) return null;
    // The feed's reading (the backend's): taken once for every visitor and
    // bound to the game; here it is bound to this page's forecast too.
    if (feed != null && !feed.preview) {
      try {
        final served = await feed.weatherFor(bundle.member.gameId);
        if (served != null) {
          final reading = KickoffWeather({
            ...served,
            'forecastDigest': bundle.member.digest,
          });
          if (reading.matches(bundle, venue.stadium) &&
              reading.covers(kickoff)) {
            return reading;
          }
        }
      } catch (_) {
        // A feed reading that cannot be read leaves the dated API lookup.
      }
    }
    try {
      return await OpenMeteo.shared.kickoffWeather(
        bundle,
        venue,
        kickoff: kickoff,
      );
    } catch (_) {
      return null;
    }
  }
}
