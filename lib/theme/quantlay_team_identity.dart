import 'package:flutter/material.dart';

/// A team's identity for matchup imagery: its short mark, its two published
/// colors, and where its photography lives.
///
/// Published colors remain local to team media. The shared MatchupScene reads
/// the provenance manifest for full names and season-specific imagery; optional
/// portrait fields below are retained for callers of the original identity API.
@immutable
class QuantlayTeamIdentity {
  const QuantlayTeamIdentity({
    required this.abbreviation,
    required this.primary,
    required this.secondary,
    this.asset,
    this.focal = Alignment.center,
  });

  /// The mark shown when photography is unavailable.
  final String abbreviation;

  /// Published team colors. Small UI marks adapt these through
  /// QuantlayTeamColorTheme; they never tint a player's text or data.
  /// Dedicated matchup artwork retains its separate identity field policy.
  final Color primary, secondary;

  /// Path to this team's helmet portrait, or null while none is supplied.
  final String? asset;

  /// The focal point of the safe crop.
  final Alignment focal;
}

/// Team identity keyed by the team name the fixtures use.
abstract final class QuantlayTeams {
  static const table = <String, QuantlayTeamIdentity>{
    'Arizona': QuantlayTeamIdentity(
      abbreviation: 'ARI',
      primary: Color(0xff97233f),
      secondary: Color(0xffffb612),
    ),
    'Atlanta': QuantlayTeamIdentity(
      abbreviation: 'ATL',
      primary: Color(0xffa71930),
      secondary: Color(0xffa5acaf),
    ),
    'Baltimore': QuantlayTeamIdentity(
      abbreviation: 'BAL',
      primary: Color(0xff241773),
      secondary: Color(0xff9e7c0c),
    ),
    'Buffalo': QuantlayTeamIdentity(
      abbreviation: 'BUF',
      primary: Color(0xff00338d),
      secondary: Color(0xffc60c30),
    ),
    'Carolina': QuantlayTeamIdentity(
      abbreviation: 'CAR',
      primary: Color(0xff0085ca),
      secondary: Color(0xffbfc0bf),
    ),
    'Chicago': QuantlayTeamIdentity(
      abbreviation: 'CHI',
      primary: Color(0xff0b162a),
      secondary: Color(0xffc83803),
    ),
    'Cincinnati': QuantlayTeamIdentity(
      abbreviation: 'CIN',
      primary: Color(0xff1b1b1b),
      secondary: Color(0xfffb4f14),
    ),
    'Cleveland': QuantlayTeamIdentity(
      abbreviation: 'CLE',
      primary: Color(0xff311d00),
      secondary: Color(0xffff3c00),
    ),
    'Dallas': QuantlayTeamIdentity(
      abbreviation: 'DAL',
      primary: Color(0xff041e42),
      secondary: Color(0xff869397),
    ),
    'Denver': QuantlayTeamIdentity(
      abbreviation: 'DEN',
      primary: Color(0xff0c2340),
      secondary: Color(0xfffb4f14),
    ),
    'Detroit': QuantlayTeamIdentity(
      abbreviation: 'DET',
      primary: Color(0xff0076b6),
      secondary: Color(0xffb0b7bc),
    ),
    'Green Bay': QuantlayTeamIdentity(
      abbreviation: 'GB',
      primary: Color(0xff203731),
      secondary: Color(0xffffb612),
    ),
    'Houston': QuantlayTeamIdentity(
      abbreviation: 'HOU',
      primary: Color(0xff03202f),
      secondary: Color(0xffa71930),
    ),
    'Indianapolis': QuantlayTeamIdentity(
      abbreviation: 'IND',
      primary: Color(0xff002c5f),
      secondary: Color(0xffa5acaf),
    ),
    'Jacksonville': QuantlayTeamIdentity(
      abbreviation: 'JAX',
      primary: Color(0xff006778),
      secondary: Color(0xffd7a22a),
    ),
    'Kansas City': QuantlayTeamIdentity(
      abbreviation: 'KC',
      primary: Color(0xffe31837),
      secondary: Color(0xffffb81c),
    ),
    'Las Vegas': QuantlayTeamIdentity(
      abbreviation: 'LV',
      primary: Color(0xff1b1b1b),
      secondary: Color(0xffa5acaf),
    ),
    'Los Angeles': QuantlayTeamIdentity(
      abbreviation: 'LAR',
      primary: Color(0xff003594),
      secondary: Color(0xffffa300),
    ),
    'Los Angeles Chargers': QuantlayTeamIdentity(
      abbreviation: 'LAC',
      primary: Color(0xff0080c6),
      secondary: Color(0xffffc20e),
    ),
    'Miami': QuantlayTeamIdentity(
      abbreviation: 'MIA',
      primary: Color(0xff008e97),
      secondary: Color(0xfffc4c02),
    ),
    'Minnesota': QuantlayTeamIdentity(
      abbreviation: 'MIN',
      primary: Color(0xff4f2683),
      secondary: Color(0xffffc62f),
    ),
    'New England': QuantlayTeamIdentity(
      abbreviation: 'NE',
      primary: Color(0xff002244),
      secondary: Color(0xffc60c30),
    ),
    'New Orleans': QuantlayTeamIdentity(
      abbreviation: 'NO',
      primary: Color(0xff2b2621),
      secondary: Color(0xffd3bc8d),
    ),
    'New York Giants': QuantlayTeamIdentity(
      abbreviation: 'NYG',
      primary: Color(0xff0b2265),
      secondary: Color(0xffa71930),
    ),
    'New York Jets': QuantlayTeamIdentity(
      abbreviation: 'NYJ',
      primary: Color(0xff125740),
      secondary: Color(0xffd6d6d6),
    ),
    'Philadelphia': QuantlayTeamIdentity(
      abbreviation: 'PHI',
      primary: Color(0xff004c54),
      secondary: Color(0xffa5acaf),
    ),
    'Pittsburgh': QuantlayTeamIdentity(
      abbreviation: 'PIT',
      primary: Color(0xff1b1b1b),
      secondary: Color(0xffffb612),
    ),
    'San Francisco': QuantlayTeamIdentity(
      abbreviation: 'SF',
      primary: Color(0xffaa0000),
      secondary: Color(0xffb3995d),
    ),
    'Seattle': QuantlayTeamIdentity(
      abbreviation: 'SEA',
      primary: Color(0xff002244),
      secondary: Color(0xff69be28),
    ),
    'Tampa Bay': QuantlayTeamIdentity(
      abbreviation: 'TB',
      primary: Color(0xffd50a0a),
      secondary: Color(0xffb1babf),
    ),
    'Tennessee': QuantlayTeamIdentity(
      abbreviation: 'TEN',
      primary: Color(0xff0c2340),
      secondary: Color(0xff4b92db),
    ),
    'Washington': QuantlayTeamIdentity(
      abbreviation: 'WAS',
      primary: Color(0xff5a1414),
      secondary: Color(0xffffb612),
    ),
  };

  /// The identity for [team], or a neutral one so an unknown name still
  /// renders a usable matchup.
  static QuantlayTeamIdentity of(String team) =>
      table[team] ??
      QuantlayTeamIdentity(
        abbreviation: team.isEmpty
            ? '—'
            : team
                  .split(' ')
                  .map((word) => word.characters.first)
                  .take(3)
                  .join()
                  .toUpperCase(),
        primary: const Color(0xff3a3c38),
        secondary: const Color(0xffb8b1a9),
      );

  /// Codes in saved populations use LA; the published identity uses LAR.
  /// Both resolve to the same unchanged brand colors.
  static QuantlayTeamIdentity? byCode(String code) {
    final canonical = code.trim().toUpperCase();
    return table[code] ?? _codes[canonical == 'LA' ? 'LAR' : canonical];
  }

  static final _codes = {
    for (final team in table.values) team.abbreviation: team,
  };

  /// The name the app calls a team by (its place, or place and nickname where two teams share it: "Los Angeles",
  /// "Los Angeles Chargers"), from its league code; none for a code it doesn't know.
  static String? nameOf(String code) {
    final canonical = code.trim().toUpperCase() == 'LA' ? 'LAR' : code.trim().toUpperCase();
    return _names[canonical];
  }

  static final _names = {
    for (final entry in table.entries) entry.value.abbreviation: entry.key,
  };

  /// True when every fixture name resolves to a published identity.
  static bool covers(Iterable<String> teams) => teams.every(table.containsKey);
}
