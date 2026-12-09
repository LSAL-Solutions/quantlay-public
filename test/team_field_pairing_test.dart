import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/theme.dart';
import 'package:quantlay/widgets/pigment_game_card.dart';
import 'package:quantlay/widgets/team_crest.dart';

double _gap(Color a, Color b) => math.sqrt(
  math.pow((a.r - b.r) * 255, 2) +
      math.pow((a.g - b.g) * 255, 2) +
      math.pow((a.b - b.b) * 255, 2),
);

/// The two teams of a game wear fields that read as two (owner 2026-10-15:
/// "when the 2 teams have the same similar color, home gets their color, away
/// uses the secondary color"): the home side always its own, the away side its
/// second colour where the two would read as one.
void main() {
  test('teams whose fields read as one: home keeps its colour, away steps', () {
    // Atlanta's red and Arizona's, Baltimore's purple-black and Buffalo's navy, and New England's navy and
    // Chicago's read as one colour on their own.
    for (final (away, home) in [('ATL', 'ARI'), ('BAL', 'BUF'), ('NE', 'CHI')]) {
      final own = GameCardPigment.forCode(away).field;
      final pair = GameCardPigment.pair(away, home);
      expect(
        _gap(own, GameCardPigment.forCode(home).field),
        lessThan(GameCardPigment.apart),
        reason: '$away at $home read as one colour on their own',
      );
      expect(pair.home.field, GameCardPigment.forCode(home).field);
      expect(pair.away.field, isNot(own), reason: '$away steps off its colour');
      expect(
        _gap(pair.away.field, pair.home.field),
        greaterThanOrEqualTo(GameCardPigment.apart),
        reason: '$away at $home read as two after the step',
      );
      // The ink on each field still clears the card's contrast.
      for (final p in [pair.away, pair.home]) {
        final a = p.ink.computeLuminance(), b = p.field.computeLuminance();
        expect(
          (math.max(a, b) + .05) / (math.min(a, b) + .05),
          greaterThanOrEqualTo(4.5),
        );
      }
    }
  });

  test('teams that already read as two keep their own colours', () {
    for (final (away, home) in [('ARI', 'CAR'), ('ATL', 'DET'), ('ATL', 'JAX')]) {
      final pair = GameCardPigment.pair(away, home);
      expect(pair.away.field, GameCardPigment.forCode(away).field);
      expect(pair.home.field, GameCardPigment.forCode(home).field);
    }
  });

  test('every pairing ends with two fields apart, or the away side unchanged', () {
    const codes = [
      'ARI', 'ATL', 'BAL', 'BUF', 'CAR', 'CHI', 'CIN', 'CLE', 'DAL', 'DEN', 'DET',
      'GB', 'HOU', 'IND', 'JAX', 'KC', 'LAC', 'LA', 'LV', 'MIA', 'MIN', 'NE', 'NO',
      'NYG', 'NYJ', 'PHI', 'PIT', 'SEA', 'SF', 'TB', 'TEN', 'WAS',
    ];
    var stepped = 0;
    for (final away in codes) {
      for (final home in codes) {
        if (away == home) continue;
        final pair = GameCardPigment.pair(away, home);
        expect(pair.home.field, GameCardPigment.forCode(home).field);
        if (pair.away.field != GameCardPigment.forCode(away).field) {
          stepped++;
          expect(
            _gap(pair.away.field, pair.home.field),
            greaterThanOrEqualTo(GameCardPigment.apart),
            reason: '$away at $home stepped to a field that is still near',
          );
        }
      }
    }
    expect(stepped, greaterThan(0));
  });

  test("the Giants' navy mark is drawn in its dark artwork on a dark ground", () {
    expect(QCrestRule.darkArtwork, contains('NYG'));
  });

  test('the header and the bars wear one pair for every game (owner 2026-10-22: "the bars have red for NE but the '
      'team logo thing has blue … these need to match … this should be in the token logic")', () {
    const codes = [
      'ARI', 'ATL', 'BAL', 'BUF', 'CAR', 'CHI', 'CIN', 'CLE', 'DAL', 'DEN', 'DET',
      'GB', 'HOU', 'IND', 'JAX', 'KC', 'LAC', 'LA', 'LV', 'MIA', 'MIN', 'NE', 'NO',
      'NYG', 'NYJ', 'PHI', 'PIT', 'SEA', 'SF', 'TB', 'TEN', 'WAS',
    ];
    for (final away in codes) {
      for (final home in codes) {
        if (away == home) continue;
        final header = GameCardPigment.pair(away, home);
        final (awayBar, homeBar) = QuantlayBarTokens.teamPair(away, home);
        expect(header.away.field, awayBar, reason: '$away at $home');
        expect(header.home.field, homeBar, reason: '$away at $home');
      }
    }
    // New England's navy steps to its red beside Chicago's, the home side's.
    final ne = GameCardPigment.pair('NE', 'CHI');
    expect(ne.away.field, isNot(GameCardPigment.forCode('NE').field));
    expect(ne.home.field, GameCardPigment.forCode('CHI').field);
    expect(ne.away.field.r, greaterThan(ne.away.field.b), reason: 'red, not another blue');
  });
}
