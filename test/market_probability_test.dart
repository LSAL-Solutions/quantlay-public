import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_probability.dart';

void main() {
  MarketDefinition line(MarketComparator comparator, double value) =>
      MarketDefinition(
        gameId: 'test',
        family: MarketFamily.total,
        period: MarketPeriod.fullGame,
        entity: 'G',
        subject: 'Game',
        species: 'TOTAL',
        comparator: comparator,
        line: value,
      );
  MarketQuote quote(String id, {String source = 'book', int minutes = 0}) =>
      MarketQuote(
        id: id,
        offerId: id,
        source: source,
        american: -110,
        quotedAt: DateTime.utc(2026, 9, 20, 12, minutes),
        status: MarketQuoteStatus.active,
      );
  test('matched complementary prices remove their common margin', () {
    final over = line(MarketComparator.over, 47.5),
        under = line(MarketComparator.under, 47.5);
    final result = quotedProbability(over, quote('over'), [
      (under, quote('under')),
    ]);
    expect(result.chance, .5);
    expect(result.marginRemoved, isTrue);
  });
  test(
    'a different-source, old, or noncomplementary side stays unadjusted',
    () {
      final over = line(MarketComparator.over, 47.5), q = quote('over');
      for (final counterpart in [
        (line(MarketComparator.under, 47.5), quote('under', source: 'other')),
        (line(MarketComparator.under, 47.5), quote('under', minutes: 3)),
        (line(MarketComparator.under, 46.5), quote('under')),
      ]) {
        final result = quotedProbability(over, q, [counterpart]);
        expect(result.chance, q.impliedChance);
        expect(result.marginRemoved, isFalse);
      }
    },
  );
}
