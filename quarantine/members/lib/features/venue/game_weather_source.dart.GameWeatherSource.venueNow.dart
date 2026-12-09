// Cut from lib/features/venue/game_weather_source.dart on 2026-09-24 (stale-code quarantine).
// Symbols: GameWeatherSource.venueNow.
// Why stale: Only ConditionsPanel (quarantined) called it.
// Line numbers are those in the file before any cut this session.
// To restore: paste each block back at its line. Not a standalone library; not analyzed.

// ---- lib/features/venue/game_weather_source.dart lines 42-46 (GameWeatherSource.venueNow) ----
  /// The same, at once, once any page has read the schedule; the home club's
  /// venue until then.
  static Venue? venueNow(GameIdentity bundle) => _known == null
      ? Venues.of(bundle.home)
      : Venues.at(_known![bundle.member.gameId], bundle.home);

// ---- lib/features/venue/game_weather_source.dart line 17: the field venueNow read, cut with it ----
  static Map<String, String>? _known;

// ---- lib/features/venue/game_weather_source.dart line 31, inside _schedule: the only write to
// _known. It now reads `return stadiums;` (same value, no store). To restore, put back: ----
//          return _known = stadiums;
