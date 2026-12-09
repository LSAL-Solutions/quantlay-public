import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';

import 'support/colour_metrics.dart';
import 'theme_test.dart' show contrast;

/// The tones the site chrome itself wears. A team field that lands on one of these is the
/// defect the user reported: the card stops being a card and becomes the page.
const siteChrome = <String, Color>{
  'surface': Color(0xff242524),
  'surfaceContainerLowest': Color(0xff1c1e1d),
  'surfaceContainerLow': Color(0xff2a2c2c),
  'surfaceContainer': Color(0xff303233),
  'surfaceContainerHigh': Color(0xff383b3c),
  'surfaceContainerHighest': Color(0xff414244),
  'lightSurface': Color(0xffeee8de),
  'lightContainerLow': Color(0xffe8e1d6),
  'lightContainer': Color(0xffe0d7ca),
  'lightContainerHigh': Color(0xffd8cdbd),
  'lightContainerHighest': Color(0xffcdbfae),
  'toolsClaySociety': Color(0xffd9cac6),
  'toolsClaySebastian': Color(0xffccb3ad),
  'toolsClayPoe': Color(0xff573c3c),
  'toolsClayMeritage': Color(0xff604141),
};

/// The plaster as it ships: bone and carbon pooled over the field. The same
/// conservative stack the original tactile test used — both light pools and the
/// grain at their full opacity — so a surface is judged against the brightest
/// and darkest pixel the finish can produce.
Color lift(Color c, double delta) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness + delta).clamp(0, 1)).toColor();
}

Iterable<Color> finished(Color field) sync* {
  final tactile = QuantlayTactile.fromScheme(QuantlayColors.dark);
  final away = QuantlayMatchupStyle.inkFor(field) == QuantlayColors.bone
      ? -1.0
      : 1.0;
  for (var v = 0; v < 3; v++) {
    final step = lift(field, away * v * .018);
    yield step;
    var light = step, shade = step;
    const m = QuantlayTactile.mediaStrength;
    for (final factor in [m, m, .4 * m]) {
      light = Color.alphaBlend(
        tactile.light.withValues(alpha: tactile.light.a * factor),
        light,
      );
      shade = Color.alphaBlend(
        tactile.shade.withValues(alpha: tactile.shade.a * factor),
        shade,
      );
    }
    yield light;
    yield shade;
  }
}

void main() {
  final plasters = QuantlayTeamPlasters.table;

  test('every team has a plaster', () {
    expect(plasters.length, QuantlayTeams.table.length);
    for (final team in QuantlayTeams.table.values) {
      expect(
        plasters[team.abbreviation],
        isNotNull,
        reason: '${team.abbreviation} has no plaster',
      );
    }
  });

  test('ink stays readable over the finished surface, not just the flat fill', () {
    plasters.forEach((abbr, p) {
      for (final tone in [p.base, p.lighter, p.deeper]) {
        // The ink is chosen per surface, so a light plaster is judged against charcoal
        // and a deep one against bone. A flat swatch is not enough: #674d93 clears 5.63
        // flat and only 3.59 once the grain is on it.
        final ink = QuantlayMatchupStyle.inkFor(tone).withValues(alpha: .9);
        for (final surface in finished(tone)) {
          // 4.0 under the user's 19 Sep ruling (brush at .6 on team fields);
          // the painter-measured law is test/team_plaster_ink_scan_test.dart.
          expect(
            contrast(ink, surface),
            greaterThanOrEqualTo(4.0),
            reason: '$abbr on ${tone.toARGB32().toRadixString(16)}',
          );
        }
      }
    });
  });

  test('no team wears a tone the site chrome already wears', () {
    plasters.forEach((abbr, p) {
      siteChrome.forEach((name, chrome) {
        expect(
          deltaE2000(p.base, chrome),
          greaterThanOrEqualTo(10),
          reason:
              '$abbr sits on top of $name — this is the defect the old hue-bucket '
              'mapping had, where Carolina was ΔE2000 2.63 from surfaceContainerHigh',
        );
      });
    });
  });

  test('no two teams share a tone', () {
    final entries = plasters.entries.toList();
    for (var i = 0; i < entries.length; i++) {
      for (var j = i + 1; j < entries.length; j++) {
        final gap = deltaE2000(entries[i].value.base, entries[j].value.base);
        expect(
          gap,
          greaterThan(3),
          reason:
              '${entries[i].key} and ${entries[j].key} are the same plaster. The old '
              'mapping had 32 teams on 8 deep tones with ARI/KC/SF/WAS bit-identical.',
        );
      }
    }
  });

  test('a card never reads as one slab', () {
    // Every ordered pairing, not just the fixtures, because any two teams can meet.
    final abbrs = plasters.keys.toList();
    for (final away in abbrs) {
      for (final home in abbrs) {
        if (away == home) continue;
        final (a, h) = QuantlayMatchupStyle.pair(
          QuantlayTeams.table.values.firstWhere((t) => t.abbreviation == away),
          QuantlayTeams.table.values.firstWhere((t) => t.abbreviation == home),
        );
        expect(
          deltaE2000(a.field, h.field),
          greaterThan(6),
          reason: '$away at $home reads as a single field',
        );
      }
    }
  });

  test('a team keeps its own colour', () {
    // Recognition is a hard gate, so it is asserted rather than optimised: the plaster
    // carries real chroma unless the team's own identity is neutral.
    const neutralIdentities = {'LV'};
    plasters.forEach((abbr, p) {
      final chroma = () {
        final lab = cieLab(p.base);
        return (lab.a * lab.a + lab.b * lab.b);
      }();
      if (neutralIdentities.contains(abbr)) return;
      expect(
        chroma,
        greaterThan(100), // C* > 10
        reason: '$abbr has been washed out to a near neutral',
      );
    });
  });
}
