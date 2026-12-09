import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/venue/game_hero_header.dart';
import 'package:quantlay/theme.dart';

import 'support/explorer_fixture.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + .05) / (math.min(x, y) + .05);
}

/// On a game's page the bars that set one team against the other wear the
/// two teams' own colours (owner 2026-10-08), from the bar tokens; the
/// game header is straight on every width.
void main() {
  for (final theme in [QuantlayTheme.light, QuantlayTheme.dark]) {
    final dark = theme.brightness == Brightness.dark;
    test('a game\'s bars wear its two teams\' colours${dark ? ' (dark)' : ''}',
        () {
      final sheet = QuantlaySurfaces.fromScheme(theme.colorScheme).sheet;
      final bars = QuantlayBarTokens.fromScheme(theme.colorScheme);
      expect(bars.teams, isEmpty);
      expect(
        bars.teamBar('PIT', bars.lead),
        bars.lead,
        reason: 'off a game page, the leader teal',
      );
      final game = bars.forGame('PIT', 'IND', ground: sheet);
      expect(game.teams.keys, {'PIT', 'IND'});
      expect(game.teamBar('IND', game.other), game.teams['IND']);
      expect(game.teams['PIT'], isNot(game.teams['IND']));
      for (final c in game.teams.values) {
        expect(_contrast(c, sheet), greaterThanOrEqualTo(2.99));
      }
      expect(game.lead, bars.lead, reason: 'the rest of the tokens stand');
    });
  }

  test('the bars wear the header\'s colours: Houston at Jacksonville is red', () {
    // The header steps Houston to its red where the two would read as one;
    // the bars took the plasters, and showed Houston teal beside Jacksonville
    // (owner 2026-10-15: "should match team color houston card is red").
    final header = QuantlayTeamFields.pair('HOU', 'JAX');
    final (hou, jax) = QuantlayBarTokens.teamPair('HOU', 'JAX');
    expect(hou, header.away.field);
    expect(jax, header.home.field);
    expect(HSLColor.fromColor(hou).hue, anyOf(lessThan(20), greaterThan(340)),
        reason: 'Houston reads red');
  });

  test('two blue teams: the away side wears its own second colour', () {
    // Buffalo's cobalt and its deeper shade both read as the Rams' blue, so
    // the Bills step to their red, never the site's mineral (owner
    // 2026-10-11: "bill should fallback to its secondary color").
    final (buf, la) = QuantlayBarTokens.teamPair('BUF', 'LA');
    expect(
      buf,
      QuantlayTeamFields.fromColor(QuantlayTeams.byCode('BUF')!.secondary).field,
    );
    expect(la, QuantlayTeamFields.forCode('LA').field);
    // Every pairing keeps both teams in their own colours, told apart.
    final mineral = [
      for (final away in QuantlayTeamPlasters.table.keys)
        for (final home in QuantlayTeamPlasters.table.keys)
          if (away != home)
            if (QuantlayBarTokens.teamPair(away, home) case (final a, final h)
                when a == QuantlayColors.mineral ||
                    h == QuantlayColors.mineral ||
                    a == h)
              '$away@$home',
    ];
    expect(mineral, isEmpty, reason: 'a team always wears its own colour');
  });

  testWidgets('the game page\'s scope hands everything in it the teams', (
    tester,
  ) async {
    late QuantlayBarTokens inside;
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Builder(
          builder: (context) => QuantlayBarTokens.scope(
            context,
            away: 'TB',
            home: 'DAL',
            child: Builder(
              builder: (context) {
                inside = QuantlayBarTokens.of(context);
                return const SizedBox();
              },
            ),
          ),
        ),
      ),
    );
    expect(inside.teams.keys, {'TB', 'DAL'});
    expect(
      Theme.of(tester.element(find.byType(SizedBox))).extension<QuantlaySurfaces>(),
      isNotNull,
      reason: 'the other tokens carry through',
    );
  });

  testWidgets('a team\'s column speaks for its team; off a game it is unchanged', (
    tester,
  ) async {
    late QuantlayBarTokens column, alone;
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: Builder(
          builder: (context) => Column(
            children: [
              QuantlayBarTokens.scope(
                context,
                away: 'TB',
                home: 'DAL',
                child: QuantlayTeamBars(
                  team: 'DAL',
                  child: Builder(
                    builder: (context) {
                      column = QuantlayBarTokens.of(context);
                      return const SizedBox();
                    },
                  ),
                ),
              ),
              QuantlayTeamBars(
                team: 'DAL',
                child: Builder(
                  builder: (context) {
                    alone = QuantlayBarTokens.of(context);
                    return const SizedBox();
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    expect(column.side, column.teams['DAL']);
    expect(column.sideBar(Colors.red), column.teams['DAL']);
    expect(column.sideWash(Colors.black), isNotNull);
    expect(alone.side, isNull, reason: 'no game, no team colour');
    expect(alone.sideBar(Colors.red), Colors.red);
  });

  testWidgets('the game header is straight on a wider page', (tester) async {
    final ExplorerBundle bundle = await testExplorerRepository().load(
      '2026_01_DEN_KC',
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1200, 600);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.light,
        home: Scaffold(
          body: GameHeroHeader(
            bundle: bundle,
            assets: ExplorerTestAssets(),
            scene: false,
          ),
        ),
      ),
    );
    expect(find.byKey(const ValueKey('game-hero-card')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
