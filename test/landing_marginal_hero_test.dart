import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';
import 'package:quantlay/features/landing/home_page.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/game_reading_repository.dart';
import 'package:quantlay/theme.dart';

import 'support/marginal_forecast_fixture.dart';

/// The landing's hero on the marginal engine (owner 2026-10-11): the
/// simulator's formatting in the engine's words, its figure the players with
/// props tonight ("more familiar to the users' expectations"), and nothing of
/// the simulator shown while the reading loads ("as we replace remove things
/// do not leave it").
class _Landing {
  _Landing({Map<String, int>? lines})
    : assets = MarginalFixtureAssets(full: marginalFixture(), lines: lines) {
    // The page features a game with a published reading and a kickoff: the
    // fixture's game, a day ahead.
    assets.json('assets/explorer/schedule.json', {
      'object': 'QuantlayScheduleV1',
      'games': [
        {
          'gameId': marginalGameId,
          'season': 2026,
          'week': 4,
          'away': {'code': 'TEN', 'name': 'Tennessee'},
          'home': {'code': 'BAL', 'name': 'Baltimore'},
          'kickoff': DateTime.now()
              .toUtc()
              .add(const Duration(days: 1))
              .toIso8601String(),
          'stadium': 'M&T Bank Stadium',
        },
      ],
    });
  }

  final MarginalFixtureAssets assets;
  late final explorer = ExplorerController(
    repository: ExplorerRepository(assets: assets),
  );
  late final readings = GameReadingRepository(assets: assets);

  Future<GameReading> reading(WidgetTester tester) async {
    late GameReading r;
    await tester.runAsync(() async {
      explorer.registerPublishedMembers([marginalPublishedMember()]);
      await explorer.load(marginalGameId);
      r = await readings.load(
        marginalGameId,
        forecastDigest: marginalPredictionId,
      );
    });
    return r;
  }

  Future<void> pump(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1280, 2000);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: QuantlayTheme.dark,
        home: Scaffold(
          body: HomePage(
            explorer: explorer,
            week: null,
            readings: readings,
            onOpenGame: (_) {},
            onWhatIf: (_) {},
            onWeek: () {},
            onTrackRecord: () {},
          ),
        ),
      ),
    );
  }

  /// Lets the page read the game through the asset IO zone.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 250));
    }
    await tester.pump(const Duration(seconds: 3));
  }

  Future<void> dispose(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    explorer.dispose();
  }
}

/// Nothing of the simulator anywhere on the page. (The hero card's own
/// "/100" becomes "in 100" with its development wording, #78.)
void _noSimulator() {
  for (final words in [
    'sims',
    'simulat',
    'played ',
    '8,192',
    'held out and tested',
  ]) {
    expect(find.textContaining(words), findsNothing, reason: words);
    expect(
      find.bySemanticsLabel(RegExp(RegExp.escape(words))),
      findsNothing,
      reason: words,
    );
  }
}

void main() {
  testWidgets('with line coverage the headline counts the players with props', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final landing = _Landing(lines: const {'players': 1, 'props': 2});
    final reading = await landing.reading(tester);
    expect(reading.lineCoverage?.players, 1);
    await landing.pump(tester);
    await landing.settle(tester);
    expect(tester.takeException(), isNull);
    expect(
      find.bySemanticsLabel(RegExp('game, from 1 player up\\.')),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        // Findings only, with no clock word (a 9:30 AM game is not
        // "tonight"): the periods it reads are a feature, not a figure.
        RegExp(r'^1 player with props, 2 book lines answered$'),
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('See how likely every player line is'),
      findsOneWidget,
    );
    _noSimulator();
    semantics.dispose();
    await landing.dispose(tester);
  });

  testWidgets('before the publisher counts lines the headline has no figure', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final landing = _Landing();
    final reading = await landing.reading(tester);
    expect(reading.lineCoverage, isNull);
    await landing.pump(tester);
    await landing.settle(tester);
    expect(tester.takeException(), isNull);
    expect(
      find.bySemanticsLabel(RegExp('game, from the players up\\.')),
      findsOneWidget,
    );
    final forecasts = reading.propsCount ?? reading.props.length;
    expect(
      find.bySemanticsLabel(
        RegExp('^$forecasts player forecasts\$'),
      ),
      findsOneWidget,
    );
    _noSimulator();
    semantics.dispose();
    await landing.dispose(tester);
  });

  testWidgets('while the reading loads nothing of the simulator shows', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    final landing = _Landing(lines: const {'players': 1, 'props': 2});
    await landing.pump(tester);
    await tester.pump();
    expect(tester.takeException(), isNull);
    _noSimulator();
    semantics.dispose();
    await landing.dispose(tester);
  });

  test('line coverage refuses counts that cannot describe the rows', () {
    expect(LineCoverage.decode(null, propsCount: 10), isNull);
    final ok = LineCoverage.decode({'players': 3, 'props': 7}, propsCount: 10)!;
    expect((ok.players, ok.props), (3, 7));
    for (final bad in <Object>[
      {'players': 4, 'props': 3}, // more lined players than lined rows
      {'players': 1, 'props': 11}, // more lined rows than rows
      {'players': -1, 'props': 0},
      {'players': '3', 'props': 7},
      [3, 7],
    ]) {
      expect(
        () => LineCoverage.decode(bad, propsCount: 10),
        throwsFormatException,
        reason: '$bad',
      );
    }
  });
}
