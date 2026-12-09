import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/live/live_game_read.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  // The quick questions ask at the game's own lines: the saved 42.5 total
  // and DraftKings' KC −2.5.
  setUpAll(rememberPulledLines);
  test('weighted effective support uses squared weights, not their sum', () {
    final support = LiveSupport.resolve([0, 2, 4], 1);
    final sum = support.weights.fold(0.0, (a, b) => a + b);
    final squares = support.weights.fold(0.0, (a, b) => a + b * b);
    expect(support.effective, closeTo(sum * sum / squares, 1e-12));
    expect(support.weightSum, sum);
    expect(support.refilling, isFalse);
    expect(LiveSupport.resolve([], 1).effective, 0);
  });

  test('joint score histories preserve extreme futures and reject different scores', () {
    final observed = ExplorerPath(-1, [7, 7, 7, 7], [7, 13, 13, 13], false);
    final paths = [
      ExplorerPath(0, [7, 7, 40, 120], [7, 13, 70, 176], false),
      ExplorerPath(1, [7, 7, -40, -100], [7, 13, 70, 180], false),
      ExplorerPath(2, [7, 7, 10, 10], [7, 27, 30, 30], false),
      ExplorerPath(3, [3, 7, 10, 10], [3, 13, 30, 30], false),
    ];
    final support = LiveSupport.scoreHistory(paths, observed, 1);
    expect(support.weights, [1, 1, 0, 0]);
    expect(support.effective, 2);
    expect(support.refilling, isFalse);
  });

  test(
    'changing the market question does not change real state support',
    () async {
      final bundle = await leadBundle();
      LiveGameRead read(ExplorerQuestion question) => LiveGameRead(
        bundle: bundle,
        question: question,
        live: true,
        game: bundle.paths[42],
        completed: 1,
        progress: .6,
        marginNow: 7,
        totalNow: 13,
        scoreboard: 'test',
        sourceLine: 'fixture',
      );
      final a = read(ExplorerQuestion.homeBySeven);
      final b = read(ExplorerQuestion.over);
      // KC by 3 or more, and over the saved 42.5.
      expect(a.threshold, 3);
      expect(b.threshold, 42.5);
      expect(a.support.weights, b.support.weights);
      expect(a.support.effective, b.support.effective);
      expect(a.liveShare, isNull);
      expect(b.liveShare, isNull);
      expect(a.reading, contains('displayed paths'));
      expect(a.reading, contains('A live probability cannot be determined'));
      expect(a.supportWord, isNot(contains('refilling')));
    },
  );

  test(
    'a score-only feed does not relabel the pregame number as live',
    () async {
      final bundle = await leadBundle();
      final read = LiveGameRead(
        bundle: bundle,
        question: ExplorerQuestion.over,
        live: true,
        game: bundle.paths.first,
        completed: -1,
        progress: .1,
        marginNow: 0,
        totalNow: 0,
        scoreboard: 'test',
        sourceLine: 'fixture',
      );
      expect(read.liveShare, isNull);
      expect(read.livePercent, '—');
      expect(read.savedShare, greaterThanOrEqualTo(0));
    },
  );
}
