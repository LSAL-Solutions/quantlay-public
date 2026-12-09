import 'package:flutter/material.dart';

import 'quantlay_colors.dart';

/// Which ink a plaster carries. Chosen per surface, not per side: a light plaster takes
/// charcoal and a deep one takes bone, so the whole pigment range stays usable instead of
/// only the 48 shades of 263 that were dark enough for bone.
enum QuantlayInk {
  bone(QuantlayColors.bone),
  carbon(QuantlayColors.carbon);

  const QuantlayInk(this.color);
  final Color color;
}

/// A team's approved family of plaster tones.
///
/// [base] is the team's standing treatment. [lighter] and [deeper] are the approved
/// alternates a card falls back to when the two teams on it are too close to tell apart —
/// all three are the same pigment laid at different thicknesses, so an alternate still
/// reads as that team.
///
/// Every pigment is a Portola shade sampled from the published swatches
/// (`docs/portola-palette.json`), except where a team's colour has no counterpart in an
/// architectural paint line and a digital family is recorded instead. Each entry passed
/// four hard gates, held by `test/team_plaster_test.dart`:
///
///  * recognition — the pigment's hue sits within 12° of the team's own published colour,
///    laid within 32 L\* of that colour's lightness, with its chroma not stripped. The
///    window is fixed; widening it is a deliberate act, never a solver's.
///  * text — [ink] clears 4.5:1 over the *finished* surface, including the grain extremes.
///  * finish — the pigment survives the plaster: the grain may not wash it out.
///  * ground — the tone is not one the site chrome already wears. The old hue-bucket
///    mapping drew from the site's own plaster, which is why 25 of 32 home halves
///    dissolved into the background; Anchor sits ΔE2000 1.4 from `surfaceContainerHighest`.
@immutable
class QuantlayTeamPlaster {
  const QuantlayTeamPlaster({
    required this.base,
    required this.lighter,
    required this.deeper,
    required this.ink,
    required this.pigment,
  });

  /// The team's standing treatment, and its two approved alternates.
  final Color base, lighter, deeper;

  /// The ink [base] carries.
  final QuantlayInk ink;

  /// The shade this team is laid in, kept for provenance.
  final String pigment;
}

/// Team plaster keyed by the nflverse abbreviation `QuantlayTeamIdentity` carries.
abstract final class QuantlayTeamPlasters {
  static const table = <String, QuantlayTeamPlaster>{
    // Arizona — anchor #97233F, laid in Foxy (Portola NewStandard).
    'ARI': QuantlayTeamPlaster(
      base: Color(0xff872332),
      lighter: Color(0xff872332),
      deeper: Color(0xff490e17),
      ink: QuantlayInk.bone,
      pigment: 'Foxy',
    ),
    // Atlanta — anchor #A71930, laid in Toro Rosso (Portola NewStandard).
    'ATL': QuantlayTeamPlaster(
      base: Color(0xff892325),
      lighter: Color(0xff892325),
      deeper: Color(0xff4a0e0f),
      ink: QuantlayInk.bone,
      pigment: 'Toro Rosso',
    ),
    // Baltimore — anchor #241773, laid in Nightlife (Portola NewStandard).
    'BAL': QuantlayTeamPlaster(
      base: Color(0xff3e476e),
      lighter: Color(0xff3e476e),
      deeper: Color(0xff1e233d),
      ink: QuantlayInk.bone,
      pigment: 'Nightlife',
    ),
    // Buffalo — anchor #00338D, laid in Cobalt (Portola NewStandard).
    'BUF': QuantlayTeamPlaster(
      base: Color(0xff2d4a72),
      lighter: Color(0xff2d4a72),
      deeper: Color(0xff02234f),
      ink: QuantlayInk.bone,
      pigment: 'Cobalt',
    ),
    // Carolina — anchor #0085CA, laid in Illusion (Portola NewStandard), one step
    // lighter than the sampled pigment so charcoal ink clears the plaster's carbon
    // pooling (4.71 under the conservative stack; the pigment's own step gave 4.33).
    'CAR': QuantlayTeamPlaster(
      base: Color(0xff99bbd9),
      lighter: Color(0xffbbd7f0),
      deeper: Color(0xff25435b),
      ink: QuantlayInk.carbon,
      pigment: 'Illusion',
    ),
    // Chicago — anchor #0B162A, laid in Cobalt (Portola NewStandard).
    'CHI': QuantlayTeamPlaster(
      base: Color(0xff003576),
      lighter: Color(0xff2d4a72),
      deeper: Color(0xff082449),
      ink: QuantlayInk.bone,
      pigment: 'Cobalt',
    ),
    // Cincinnati — anchor #FB4F14, laid in Hopper (Portola NewStandard).
    'CIN': QuantlayTeamPlaster(
      base: Color(0xfffe997d),
      lighter: Color(0xfffe997e),
      deeper: Color(0xffeea08a),
      ink: QuantlayInk.carbon,
      pigment: 'Hopper',
    ),
    // Cleveland — anchor #311D00, laid in Academy (Portola NewStandard).
    'CLE': QuantlayTeamPlaster(
      base: Color(0xff553500),
      lighter: Color(0xff513c20),
      deeper: Color(0xff443014),
      ink: QuantlayInk.bone,
      pigment: 'Academy',
    ),
    // Dallas — anchor #041E42, laid in Cobalt (Portola NewStandard).
    'DAL': QuantlayTeamPlaster(
      base: Color(0xff002352),
      lighter: Color(0xff11478d),
      deeper: Color(0xff002352),
      ink: QuantlayInk.bone,
      pigment: 'Cobalt',
    ),
    // Denver — anchor #00234C, laid in Illusion (Portola NewStandard).
    'DEN': QuantlayTeamPlaster(
      base: Color(0xff18364e),
      lighter: Color(0xff2c475d),
      deeper: Color(0xff0f2a3f),
      ink: QuantlayInk.bone,
      pigment: 'Illusion',
    ),
    // Detroit — anchor #004E89, laid in Cobalt (Portola NewStandard).
    'DET': QuantlayTeamPlaster(
      base: Color(0xff00428e),
      lighter: Color(0xff2d4a72),
      deeper: Color(0xff082449),
      ink: QuantlayInk.bone,
      pigment: 'Cobalt',
    ),
    // Green Bay — identity anchor #203731 kept on record; laid in a scoped DIGITAL
    // forest family (decorative anchor #2F573C, hue ≈ 153°). The paint library has no
    // dark, chromatic green at the identity anchor's 176° once the grain is applied, and
    // raising chroma there reads sea-green, so the exception is deliberate and separate.
    'GB': QuantlayTeamPlaster(
      base: Color(0xff285036),
      lighter: Color(0xff9dc2a7),
      deeper: Color(0xff1b3824),
      ink: QuantlayInk.bone,
      pigment: 'Packers Forest (digital exception)',
    ),
    // Houston — anchor #03202F, laid in Kimono (Portola NewStandard).
    'HOU': QuantlayTeamPlaster(
      base: Color(0xff004254),
      lighter: Color(0xff224957),
      deeper: Color(0xff06303d),
      ink: QuantlayInk.bone,
      pigment: 'Kimono',
    ),
    // Indianapolis — anchor #002C5F, laid in Illusion (Portola NewStandard).
    'IND': QuantlayTeamPlaster(
      base: Color(0xff294760),
      lighter: Color(0xff294760),
      deeper: Color(0xff0b2a41),
      ink: QuantlayInk.bone,
      pigment: 'Illusion',
    ),
    // Jacksonville — anchor #006778, laid in Kimono (Portola NewStandard).
    'JAX': QuantlayTeamPlaster(
      base: Color(0xff6bbfde),
      lighter: Color(0xff91baca),
      deeper: Color(0xff06303d),
      ink: QuantlayInk.carbon,
      pigment: 'Kimono',
    ),
    // Kansas City — anchor #E31837, laid in Foxy (Portola NewStandard).
    'KC': QuantlayTeamPlaster(
      base: Color(0xff75001f),
      lighter: Color(0xff7b3037),
      deeper: Color(0xff75001f),
      ink: QuantlayInk.bone,
      pigment: 'Foxy',
    ),
    // Los Angeles Chargers — anchor #007BC7, laid in Cobalt (Portola NewStandard).
    'LAC': QuantlayTeamPlaster(
      base: Color(0xff82b7ff),
      lighter: Color(0xffa7c8f8),
      deeper: Color(0xff203c64),
      ink: QuantlayInk.carbon,
      pigment: 'Cobalt',
    ),
    // Los Angeles — anchor #003594, laid in Cobalt (Portola NewStandard).
    'LAR': QuantlayTeamPlaster(
      base: Color(0xff18345a),
      lighter: Color(0xff11478d),
      deeper: Color(0xff002352),
      ink: QuantlayInk.bone,
      pigment: 'Cobalt',
    ),
    // Las Vegas — anchor #A5ACAF, laid in Magic Potion (Portola NewStandard).
    'LV': QuantlayTeamPlaster(
      base: Color(0xffb1acb6),
      lighter: Color(0xffb1acb6),
      deeper: Color(0xffb1acb6),
      ink: QuantlayInk.carbon,
      pigment: 'Magic Potion',
    ),
    // Miami — anchor #005778, laid in Kimono (Portola NewStandard).
    'MIA': QuantlayTeamPlaster(
      base: Color(0xff06303d),
      lighter: Color(0xff224957),
      deeper: Color(0xff06303d),
      ink: QuantlayInk.bone,
      pigment: 'Kimono',
    ),
    // Minnesota — anchor #4F2683, laid in a team-derived purple family (no Portola
    // purple exists). The preferred mid #674D93 carries bone ink at 4.76:1 over the
    // matte grain as the painter renders it; #5F3896 is the recorded fallback (5.76:1)
    // should the finish ever get louder again.
    'MIN': QuantlayTeamPlaster(
      base: Color(0xff553b7f),
      lighter: Color(0xffbdabe3),
      deeper: Color(0xff472a71),
      ink: QuantlayInk.bone,
      pigment: 'Vikings Purple (team-derived)',
    ),
    // New England — anchor #002244, laid in Illusion (Portola NewStandard).
    'NE': QuantlayTeamPlaster(
      base: Color(0xff0f2639),
      lighter: Color(0xff334b60),
      deeper: Color(0xff0f2639),
      ink: QuantlayInk.bone,
      pigment: 'Illusion',
    ),
    // New Orleans — anchor #9F8958, laid in Roma (Portola NewStandard).
    'NO': QuantlayTeamPlaster(
      base: Color(0xfffdd57c),
      lighter: Color(0xfffedc92),
      deeper: Color(0xffd1af66),
      ink: QuantlayInk.carbon,
      pigment: 'Roma',
    ),
    // New York Giants — anchor #0B2265, laid in Nightlife (Portola NewStandard).
    'NYG': QuantlayTeamPlaster(
      base: Color(0xff1b2246),
      lighter: Color(0xff414764),
      deeper: Color(0xff1b2246),
      ink: QuantlayInk.bone,
      pigment: 'Nightlife',
    ),
    // New York Jets — anchor #003F2D, laid in Gypsy Eyes (Portola NewStandard).
    'NYJ': QuantlayTeamPlaster(
      base: Color(0xff304a3b),
      lighter: Color(0xff304a3b),
      deeper: Color(0xff1e3427),
      ink: QuantlayInk.bone,
      pigment: 'Gypsy Eyes',
    ),
    // Philadelphia — anchor #004C54, laid in Playa (Portola NewStandard).
    'PHI': QuantlayTeamPlaster(
      base: Color(0xff1e4647),
      lighter: Color(0xff2e494a),
      deeper: Color(0xff193435),
      ink: QuantlayInk.bone,
      pigment: 'Playa',
    ),
    // Pittsburgh — anchor #FFB612, laid in Dylan (Portola NewStandard).
    'PIT': QuantlayTeamPlaster(
      base: Color(0xffd3ae5e),
      lighter: Color(0xfffcdd98),
      deeper: Color(0xffd3ae5e),
      ink: QuantlayInk.carbon,
      pigment: 'Dylan',
    ),
    // Seattle — anchor #69BE28, laid in Pioneer (Portola NewStandard).
    'SEA': QuantlayTeamPlaster(
      base: Color(0xffc7ebb1),
      lighter: Color(0xffc7ebb1),
      deeper: Color(0xffa5bb98),
      ink: QuantlayInk.carbon,
      pigment: 'Pioneer',
    ),
    // San Francisco — anchor #AA0000, laid in Copper Rose (Portola NewStandard).
    'SF': QuantlayTeamPlaster(
      base: Color(0xff772d14),
      lighter: Color(0xff733825),
      deeper: Color(0xff421e12),
      ink: QuantlayInk.bone,
      pigment: 'Copper Rose',
    ),
    // Tampa Bay — anchor #D50A0A, laid in Hopper (Portola NewStandard).
    'TB': QuantlayTeamPlaster(
      base: Color(0xff6c1900),
      lighter: Color(0xff713929),
      deeper: Color(0xff541f10),
      ink: QuantlayInk.bone,
      pigment: 'Hopper',
    ),
    // Tennessee — anchor #4495D2, laid in Illusion (Portola NewStandard).
    'TEN': QuantlayTeamPlaster(
      base: Color(0xffbbdefd),
      lighter: Color(0xffbbdefd),
      deeper: Color(0xff96b7d6),
      ink: QuantlayInk.carbon,
      pigment: 'Illusion',
    ),
    // Washington — anchor #5A1414, laid in Toro Rosso (Portola NewStandard).
    'WAS': QuantlayTeamPlaster(
      base: Color(0xff60000b),
      lighter: Color(0xff7c302f),
      deeper: Color(0xff4a0e0f),
      ink: QuantlayInk.bone,
      pigment: 'Toro Rosso',
    ),
  };

  /// The plaster for [abbreviation], or null while a team has none — callers fall back to
  /// the hue-bucket derivation so an unknown fixture still renders.
  static QuantlayTeamPlaster? of(String abbreviation) => table[abbreviation];
}
