import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import 'quantlay_reading_colors.dart';
import 'quantlay_surfaces.dart';
import 'quantlay_colors.dart';
import 'quantlay_team_fields.dart';

/// The soft bars' tokens (owner 2026-10-05, from the Mobile Refined board):
/// who wins, the edge meters, the tipping points, the matchup bars, "Also in
/// the model" and the week's rows draw from one set. The game's leader is
/// [lead] (teal), the other side [other] (mineral), even or no edge
/// [neutral]; every bar sits on [track], in one of three thicknesses. Each
/// ink clears 3:1 on the card it sits on. On a game's page the bars that set
/// one team against the other wear the two teams' own colours ([teams],
/// [teamBar]).
@immutable
class QuantlayBarTokens extends ThemeExtension<QuantlayBarTokens> {
  const QuantlayBarTokens({
    required this.lead,
    required this.other,
    required this.neutral,
    required this.track,
    this.pill = 12,
    this.bar = 10,
    this.thin = 4,
    this.gap = 3,
    this.teams = const {},
    this.side,
  });

  /// The leader's side, the other side, and a side neither.
  final Color lead, other, neutral;

  /// The ground every bar runs on: a tint of the ink, not a surface, so it
  /// reads on a card and on the well a card in a card becomes.
  final Color track;

  /// Who wins, the edge meters and the matchup bars; a tipping point's bar;
  /// a list row's bar; and the hair of card between two parts.
  final double pill, bar, thin, gap;

  /// The game's two teams in their own colours, by code (owner 2026-10-08:
  /// "change the colours on charts … to correspond to the team that it
  /// represents", "only on the bar graphs not the over under things", "the
  /// graphs that show the team vs team things"). A game's page sets them
  /// for all it holds ([scope]); elsewhere there are none.
  final Map<String, Color> teams;

  /// The team the bars beneath speak for (a team's column on the Teams tab,
  /// a watch-list row, a player's sheet): its own colour, set by
  /// [QuantlayTeamBars] where the game's page has its [teams]; null
  /// elsewhere (owner 2026-10-08: "these should have shared the original
  /// token").
  final Color? side;

  /// [side]'s ink against [leader]: the leader teal, any team else mineral.
  Color forSide(String side, String leader) => side == leader ? lead : other;

  /// A bar's ink where the bars speak for one team: its colour ([side]),
  /// else [orElse].
  Color sideBar(Color orElse) => side ?? orElse;

  /// [side] washed onto [ground] as the reading's washes are; null without
  /// a side.
  Color? sideWash(Color ground) => side == null
      ? null
      : Color.alphaBlend(side!.withValues(alpha: .16), ground);

  /// A team-against-team bar's ink for [team]: its own colour on its game's
  /// page, else [orElse].
  Color teamBar(String team, Color orElse) => teams[team] ?? orElse;

  /// These tokens for [away] at [home]: each team's plaster ([teamPair]),
  /// stepped until it clears 3:1 on [ground], the card the bars sit on.
  QuantlayBarTokens forGame(String away, String home, {required Color ground}) {
    final (a, h) = teamPair(away, home);
    return copyWith(
      teams: {away: clearOn(a, ground), home: clearOn(h, ground)},
    );
  }

  /// The two teams' bar colours: the colours the game's own header wears
  /// ([QuantlayTeamFields.pair]), so a team is the same colour in its bars as
  /// in its field (owner 2026-10-15: "should match team color houston card is
  /// red on this screen"). Houston beside Jacksonville is the red it is
  /// above, not the plaster the two would otherwise share; two blues step to
  /// the away side's second colour in the bars and the header alike.
  static (Color, Color) teamPair(String away, String home) {
    final p = QuantlayTeamFields.pair(away, home);
    return (p.away.field, p.home.field);
  }

  /// [child] with the bar tokens of [away] at [home]: everything a game's
  /// page holds draws its team-against-team bars in the two teams' colours.
  static Widget scope(
    BuildContext context, {
    required String away,
    required String home,
    required Widget child,
  }) {
    final game = of(
      context,
    ).forGame(away, home, ground: QuantlaySurfaces.of(context).sheet);
    return Theme(data: game._into(Theme.of(context)), child: child);
  }

  /// [theme] wearing these tokens in place of its own.
  ThemeData _into(ThemeData theme) => theme.copyWith(
    extensions: [
      for (final e in theme.extensions.values)
        if (e is! QuantlayBarTokens) e,
      this,
    ],
  );

  factory QuantlayBarTokens.fromScheme(ColorScheme scheme) {
    final reading = QuantlayReadingColors.fromScheme(scheme);
    final sheet = QuantlaySurfaces.fromScheme(scheme).sheet;
    return QuantlayBarTokens(
      lead: clearOn(reading.over, sheet),
      other: clearOn(QuantlayColors.mineral, sheet),
      neutral: scheme.onSurfaceVariant,
      track: scheme.onSurface.withValues(alpha: .08),
    );
  }

  static QuantlayBarTokens of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<QuantlayBarTokens>() ??
        QuantlayBarTokens.fromScheme(theme.colorScheme);
  }

  @override
  QuantlayBarTokens copyWith({
    Color? lead,
    Color? other,
    Color? neutral,
    Color? track,
    double? pill,
    double? bar,
    double? thin,
    double? gap,
    Map<String, Color>? teams,
    Color? side,
  }) => QuantlayBarTokens(
    lead: lead ?? this.lead,
    other: other ?? this.other,
    neutral: neutral ?? this.neutral,
    track: track ?? this.track,
    pill: pill ?? this.pill,
    bar: bar ?? this.bar,
    thin: thin ?? this.thin,
    gap: gap ?? this.gap,
    teams: teams ?? this.teams,
    side: side ?? this.side,
  );

  @override
  QuantlayBarTokens lerp(QuantlayBarTokens? other, double t) {
    if (other == null) return this;
    return QuantlayBarTokens(
      lead: Color.lerp(lead, other.lead, t)!,
      other: Color.lerp(this.other, other.other, t)!,
      neutral: Color.lerp(neutral, other.neutral, t)!,
      track: Color.lerp(track, other.track, t)!,
      pill: lerpDouble(pill, other.pill, t)!,
      bar: lerpDouble(bar, other.bar, t)!,
      thin: lerpDouble(thin, other.thin, t)!,
      gap: lerpDouble(gap, other.gap, t)!,
      teams: t < .5 ? teams : other.teams,
      side: Color.lerp(side, other.side, t),
    );
  }
}

/// Everything [child] draws speaks for [team]: its bars wear the team's own
/// colour ([QuantlayBarTokens.side]) where the game's page has set its teams
/// ([QuantlayBarTokens.scope]); elsewhere nothing changes.
class QuantlayTeamBars extends StatelessWidget {
  const QuantlayTeamBars({super.key, required this.team, required this.child});
  final String team;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bars = QuantlayBarTokens.of(context);
    final own = bars.teams[team];
    if (own == null) return child;
    return Theme(
      data: bars.copyWith(side: own)._into(Theme.of(context)),
      child: child,
    );
  }
}

/// [ink] stepped just far enough from [ground] to clear [ratio] (3:1, the
/// least a graphic may have): darker on a light card, lighter on a dark
/// one. The hue stays.
Color clearOn(Color ink, Color ground, {double ratio = 3}) {
  double contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return (math.max(x, y) + .05) / (math.min(x, y) + .05);
  }

  final darker = ground.computeLuminance() > .5;
  var hsl = HSLColor.fromColor(ink);
  for (var i = 0; i < 40 && contrast(hsl.toColor(), ground) < ratio; i++) {
    hsl = hsl.withLightness(
      (hsl.lightness + (darker ? -.01 : .01)).clamp(0.0, 1.0),
    );
  }
  return hsl.toColor();
}
