import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_controller.dart';
import 'package:quantlay/features/explorer/odds.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  // The margin question asks at the game's own line: DraftKings' KC −2.5.
  setUpAll(rememberPulledLines);
  test(
    'the spread question uses the real 3363/8192 chance and +144 equivalent',
    () async {
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      c.choose(ExplorerQuestion.homeBySeven);
      expect(c.comparisonCount, 3363);
      expect(c.matching.length, 196);
      expect(c.comparisonChance, 3363 / 8192);
      expect(equivalentAmericanOdds(c.comparisonChance), 144);
      expect(c.comparisonPrice, isNull);
      c.setExamplePrice(200);
      expect(c.comparisonPrice!.american, 200);
      expect(c.comparisonPrice!.impliedChance, closeTo(1 / 3, 1e-12));
      expect(c.comparisonPrice!.hypothetical, isTrue);
      expect(americanLabel(144), '+144');
      c.dispose();
    },
  );
  test('American conversion handles favourites, even money and impossible finite endpoints', () {
    expect(equivalentAmericanOdds(.6), -150);
    expect(equivalentAmericanOdds(.5), -100);
    expect(equivalentAmericanOdds(1), isNull);
    expect(equivalentAmericanOdds(0), isNull);
    expect(equivalentAmericanOdds(double.nan), isNull);
    expect(americanLabel(-150), '−150');
    for (final value in [0, 99, -99, 1000000]) {
      expect(validAmericanOdds(value), isFalse);
    }
  });
  test(
    'quotes and editable examples stay with their own game and outcome',
    () async {
      final c = ExplorerController(repository: testExplorerRepository());
      await c.load(leadGameId);
      c.choose(ExplorerQuestion.over);
      expect(c.comparisonPrice, isNull);
      c.setExamplePrice(-150);
      expect(c.comparisonPrice!.impliedChance, .6);
      expect(c.comparisonPrice!.hypothetical, isTrue);
      c.choose(ExplorerQuestion.homeBySeven);
      expect(c.comparisonPrice, isNull);
      c.setExamplePrice(200);
      expect(c.comparisonPrice!.american, 200);
      c.acceptQuote(
        ExplorerPrice(
          gameId: 'other-game',
          question: ExplorerQuestion.homeBySeven,
          american: 250,
          source: 'Test-only source',
          definition: c.marketDefinition,
          forecastDigest: c.bundle!.member.digest,
          quotedAt: DateTime.utc(2026, 9, 1),
        ),
      );
      expect(c.comparisonPrice!.american, 200);
      c.acceptQuote(
        ExplorerPrice(
          gameId: leadGameId,
          question: ExplorerQuestion.homeBySeven,
          american: 250,
          source: 'Test-only source',
          definition: c.marketDefinition,
          forecastDigest: c.bundle!.member.digest,
          quotedAt: DateTime.utc(2026, 9, 1),
        ),
      );
      expect(c.comparisonPrice!.american, 250);
      expect(c.comparisonPrice!.hypothetical, isFalse);
      c.choose(ExplorerQuestion.over);
      expect(c.comparisonPrice!.american, -150);
      await c.load('2026_01_BUF_HOU');
      c.choose(ExplorerQuestion.homeBySeven);
      expect(c.comparisonPrice, isNull);
      c.dispose();
    },
  );
  test('actual quotes require source time and a concrete outcome', () {
    expect(
      () => ExplorerPrice(
        gameId: leadGameId,
        question: ExplorerQuestion.homeBySeven,
        american: 200,
        source: 'Untimed source',
      ),
      throwsArgumentError,
    );
    expect(
      () => ExplorerPrice(
        gameId: leadGameId,
        question: ExplorerQuestion.all,
        american: 200,
        source: 'Example',
        hypothetical: true,
      ),
      throwsArgumentError,
    );
  });
}
