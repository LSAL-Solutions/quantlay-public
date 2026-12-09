import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'quantlay_colors.dart';
import 'quantlay_team_identity.dart';
import 'quantlay_team_plaster.dart';

/// A team's field colour and the ink it carries.
@immutable
class QuantlayTeamField {
  const QuantlayTeamField(this.field, this.ink);
  final Color field, ink;
}

/// The two teams' colours for one game, in one place (owner 2026-10-15:
/// "should match team color … tie into the token not one-off changes"): the
/// hero's fields ([GameCardPigment]) and the team-against-team bars
/// ([QuantlayBarTokens.teamPair]) both read it, so a team is the same colour
/// wherever a game shows it.
abstract final class QuantlayTeamFields {
  /// A team's own field, from its plaster; a plaster too light to carry the
  /// bone every team's field carries gives way to the team's own darker
  /// identity colour (owner 2026-10-22, the team text "across teams seems to
  /// differ": "white text everywhere"): Pittsburgh's, Cincinnati's, Las
  /// Vegas's and New Orleans' black, Seattle's and Tennessee's navy,
  /// Carolina's, the Chargers' and Jacksonville's deeper blue and teal.
  static QuantlayTeamField forCode(String code) {
    final family = QuantlayTeamPlasters.table[code == 'LA' ? 'LAR' : code];
    final identity = QuantlayTeams.byCode(code)?.primary;
    if (family != null && family.ink == QuantlayInk.carbon && identity != null) {
      return fromColor(identity);
    }
    return fromColor(
      family?.base ?? QuantlayColors.mineral,
      deeper: family?.deeper,
    );
  }

  /// How far apart, in RGB, two teams' colours must sit to read as two, in a
  /// field and in a bar alike (owner 2026-10-22: "the bars have red for NE
  /// but the team logo thing has blue … these need to match … this should be
  /// in the token logic"). A thin bar is where two near colours are hardest
  /// to tell apart (owner 2026-10-11: "bill should fallback to its secondary
  /// color"), so every surface asks what the bar does: two navies step, as
  /// New England's does beside Chicago's (measured over the league's 496
  /// pairings: Jacksonville and Miami are 0 apart, Dallas and the Giants 27).
  static const apart = 70.0;

  static bool _apart(Color a, Color b, double threshold) =>
      math.sqrt(
        math.pow((a.r - b.r) * 255, 2) +
            math.pow((a.g - b.g) * 255, 2) +
            math.pow((a.b - b.b) * 255, 2),
      ) >=
      threshold;

  /// The two teams' fields for one game (owner 2026-10-15: "when the 2
  /// teams have the same similar color, home gets their color, away uses
  /// the secondary color"). The home side always keeps its own; when the
  /// two would read as one, the away side takes its second colour, then its
  /// deeper plaster if that too sits near, and keeps its own where nothing
  /// stands apart.
  ///
  /// One rule for every surface a game shows ([apart]): the header's fields,
  /// the collapsed band, the live stadium and the bars.
  static ({QuantlayTeamField away, QuantlayTeamField home}) pair(
    String away,
    String home,
  ) {
    final a = forCode(away), h = forCode(home);
    if (_apart(a.field, h.field, apart)) return (away: a, home: h);
    for (final step in [
      ?QuantlayTeams.byCode(away)?.secondary,
      ?QuantlayTeamPlasters.table[away == 'LA' ? 'LAR' : away]?.deeper,
    ]) {
      final next = fromColor(step);
      if (_apart(next.field, h.field, apart)) return (away: next, home: h);
    }
    return (away: a, home: h);
  }

  /// How much lighter a game card's lightest finish paints a field than the
  /// field itself (its brushed texture): the bone still reads on that.
  static const finish = .034;

  /// A field toned from [base] as every team's is: its saturation eased, its
  /// lightness held to what carries the band's ink, [deeper] standing in
  /// for a base too light to hold bone. The ink is always the bone (owner
  /// 2026-10-22: "white text everywhere"), the field darkened, in its own
  /// hue, as far as the bone needs.
  static QuantlayTeamField fromColor(Color base, {Color? deeper}) {
    final hsl = HSLColor.fromColor(base);
    final starting = hsl.lightness > .6 && deeper != null
        ? HSLColor.fromColor(deeper)
        : hsl;
    var tone = starting
        .withSaturation(starting.saturation * .90)
        .withLightness(starting.lightness.clamp(.16, .53))
        .toColor();
    const ink = QuantlayColors.bone;
    double contrast(Color field) {
      final a = ink.computeLuminance(), b = field.computeLuminance();
      return (math.max(a, b) + .05) / (math.min(a, b) + .05);
    }

    // The card's lightest finish ([finish]) still carries the bone at 4.5:1.
    Color lightest() {
      final current = HSLColor.fromColor(tone);
      return current.withLightness((current.lightness + finish).clamp(0, 1)).toColor();
    }

    for (var step = 0;
        step < 48 && (contrast(tone) < 5.1 || contrast(lightest()) < 4.5);
        step++) {
      final current = HSLColor.fromColor(tone);
      tone = current
          .withLightness((current.lightness - .01).clamp(.08, .65))
          .toColor();
    }
    return QuantlayTeamField(tone, ink);
  }
}
