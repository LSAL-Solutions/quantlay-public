import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/backend/backend_board.dart';
import 'package:quantlay/backend/backend_readings.dart';
import 'package:quantlay/features/landing/hero_card.dart';
import 'package:quantlay/features/reading/game_reading.dart';

import 'support/backend_datastore.dart';

/// What the old reading showed and the migration dropped (owner 2026-10-14: restore it, whichever engine reads the
/// game): the landing's board ("Every line on the board, answered") from the backend's counts, and the hero's
/// strongest calls, the props to watch first.
void main() {
  const game = '2026_05_BAL_ATL';

  group('the board', () {
    test('families by the books\' species words, halves and quarters as one, most lines first', () {
      final board = BackendBoard.coverage({
        'books': 6,
        'lines': 300,
        'answered': [
          {'target': 'receiving_yards', 'horizon': 'full_game', 'lines': 40},
          {'target': 'team_margin', 'horizon': 'full_game', 'lines': 10},
          {'target': 'total_points', 'horizon': 'full_game', 'lines': 8},
          {'target': 'team_margin', 'horizon': 'q1', 'lines': 6},
          {'target': 'total_points', 'horizon': 'first_half', 'lines': 6},
          {'target': 'rush_receiving_yards', 'horizon': 'full_game', 'lines': 3},
          {'target': 'pass_rush_yards', 'horizon': 'full_game', 'lines': 3},
          {'target': 'kickoff_return_yards', 'horizon': 'full_game', 'lines': 1},
        ],
      })!;
      expect((board.books, board.lines, board.answered), (6, 300, 77));
      expect(board.families, [
        (label: 'Receiving yards', lines: 40),
        (label: 'Spreads & totals', lines: 18),
        (label: 'Halves & quarters', lines: 12),
        (label: 'Combined yards', lines: 6),
        (label: 'Kickoff return yards', lines: 1),
      ]);
    });

    test('no board when no book quotes the game; a board that answers more than it has is refused', () {
      expect(BackendBoard.coverage(null), isNull);
      expect(BackendBoard.coverage({'books': 0, 'lines': 0, 'answered': []}), isNull);
      expect(() => BackendBoard.coverage({
        'books': 1, 'lines': 2,
        'answered': [{'target': 'receptions', 'horizon': 'full_game', 'lines': 3}],
      }), throwsFormatException);
    });

    test('the summary reading carries its forecast\'s board, without loading a player row', () async {
      final backend = BackendStandIn.fixture(game);
      final forecastId = backend.rows('forecasts').single['forecast_id'];
      backend.put('forecast_board', [
        {'forecast_id': forecastId, 'game_id': game, 'kind': 'pregame', 'current': true, 'books': 4, 'lines': 120,
         'answered': [{'target': 'passing_yards', 'horizon': 'full_game', 'lines': 8}]},
      ]);
      final r = await BackendGameReadings(datastore: backend.datastore).load(game);
      expect(r.coverage?.books, 4);
      expect(r.coverage?.families, [(label: 'Passing yards', lines: 8)]);
      expect(backend.requests.map((u) => u.pathSegments.last), isNot(contains('distributions')));
    });
  });

  group('the strongest calls', () {
    Future<GameReading> full({List<String> featured = const []}) async {
      final backend = BackendStandIn.fixture(game);
      final forecastId = backend.rows('forecasts').single['forecast_id'];
      backend.put('insight_featured_props', [
        for (final (i, id) in featured.indexed)
          {'forecast_id': forecastId, 'game_id': game, 'kind': 'pregame', 'current': true, 'ordinal': i,
           'target': id.split(':').first, 'player_id': id.split(':').last},
      ]);
      final readings = BackendGameReadings(datastore: backend.datastore);
      return readings.loadProps(await readings.load(game));
    }

    test('without props to watch: the strongest leans, never a row without one first', () async {
      final r = await full();
      final calls = HeroGameCard.calls(r);
      expect(calls, isNotEmpty);
      expect(calls.every((p) => p.lean != null), isTrue);
      final leans = [for (final p in calls) p.lean!.per100];
      expect(leans, [...leans]..sort((a, b) => b.compareTo(a)));
      final strongest = r.props.where((p) => p.lean != null && !p.binary).map((p) => p.lean!.per100)
          .reduce((a, b) => a > b ? a : b);
      expect(leans.first, strongest);
    });

    test('the props to watch lead, in their order', () async {
      final leaned = (await full()).props.where((p) => p.lean != null && !p.binary).toList()
        ..sort((a, b) => a.lean!.per100.compareTo(b.lean!.per100));       // weakest first: not the lean order
      final watch = [for (final p in leaned.take(2)) p.id];
      final calls = HeroGameCard.calls(await full(featured: watch));
      expect([for (final p in calls.take(2)) p.id], watch);
    });
  });
}
