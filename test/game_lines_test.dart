import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/published_week/game_card_read.dart';
import 'package:quantlay/features/state/state_words.dart';

import 'support/explorer_fixture.dart';
import 'support/game_lines_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(GameLines.forget);

  final kickoff = DateTime.utc(2026, 9, 15, 0, 15);
  BookLine line(
    String species,
    String entity,
    double value, {
    String book = 'draftkings',
    DateTime? at,
  }) => BookLine(
    book: book,
    species: species,
    entity: entity,
    line: value,
    quotedAt: at ?? DateTime.utc(2026, 9, 15, 0, 9, 28),
  );

  test('the forecast’s own total comes first; the spread is a book’s', () {
    GameLines.rememberKickoffs({'g': kickoff});
    GameLines.rememberBook('g', [
      line('TOTAL', 'G', 47.5),
      line('SPREAD', 'H', 2.5),
      line('SPREAD', 'A', -2.5),
    ]);
    final own = GameLines.resolve(gameId: 'g', savedTotal: 42.5);
    expect(own.total!.value, 42.5);
    expect(own.total!.source, GameLineSource.forecast);
    expect(own.margin!.side, 'H');
    expect(own.margin!.value, 2.5);
    expect(own.margin!.by, 3);
    expect(own.margin!.book, 'draftkings');
    expect(own.margin!.lead, const Duration(minutes: 5, seconds: 32));
    // A summary saves no total: the book's stands in, named.
    final summary = GameLines.resolve(gameId: 'g');
    expect(summary.total!.value, 47.5);
    expect(summary.total!.source, GameLineSource.book);
  });

  test('an away favourite covers below the line; whole lines never push', () {
    GameLines.rememberKickoffs({'g': kickoff});
    GameLines.rememberBook('g', [
      line('SPREAD', 'A', 3),
      line('SPREAD', 'H', -3),
    ]);
    final m = GameLines.resolve(gameId: 'g').margin!;
    expect(m.side, 'A');
    expect(m.by, 4);
    expect(m.homeMargin, -3);
    expect(m.coveredBy(-4), isTrue);
    expect(m.coveredBy(-3), isFalse);
    expect(m.coveredBy(3), isFalse);
  });

  test('only a quote before kickoff counts, and only with a known kickoff', () {
    GameLines.rememberBook('g', [
      line('SPREAD', 'H', 6.5, at: DateTime.utc(2026, 9, 15, 1)),
      line('SPREAD', 'H', 2.5),
    ]);
    // No kickoff: nothing shows the quote came before the game.
    expect(GameLines.resolve(gameId: 'g').margin, isNull);
    // With it, the in-play quote is not the pregame line.
    expect(GameLines.resolve(gameId: 'g', kickoff: kickoff).margin!.value, 2.5);
    GameLines.rememberKickoffs({'g': kickoff});
    expect(GameLines.resolve(gameId: 'g').margin!.value, 2.5);
  });

  test('books are read in order; a pick’em names no favourite', () {
    GameLines.rememberKickoffs({'g': kickoff});
    GameLines.rememberBook('g', [
      line('SPREAD', 'H', 3.5, book: 'fanduel'),
      line('SPREAD', 'H', 0),
      line('SPREAD', 'A', 0),
    ]);
    expect(GameLines.resolve(gameId: 'g').margin, isNull);
    GameLines.forget();
    GameLines.rememberKickoffs({'g': kickoff});
    GameLines.rememberBook('g', [
      line('SPREAD', 'H', 3.5, book: 'fanduel'),
      line('TOTAL', 'G', 44.5, book: 'bovada'),
    ]);
    final lines = GameLines.resolve(gameId: 'g');
    expect(lines.margin!.book, 'fanduel');
    expect(lines.total!.book, 'bovada');
  });

  test('a catalog without main lines, or a newer one, leaves read lines', () {
    GameLines.rememberKickoffs({'g': kickoff});
    GameLines.rememberBook('g', [line('SPREAD', 'H', 2.5)]);
    GameLines.rememberBook('g', const []);
    expect(GameLines.resolve(gameId: 'g').margin!.value, 2.5);
    GameLines.rememberBook('g', [line('SPREAD', 'H', 3.5)], replace: false);
    expect(GameLines.resolve(gameId: 'g').margin!.value, 2.5);
    GameLines.rememberBook('g', [line('SPREAD', 'H', 3.5)]);
    expect(GameLines.resolve(gameId: 'g').margin!.value, 3.5);
  });

  test('a catalog gives the resolver its main full-game lines only', () {
    final at = DateTime.utc(2026, 9, 15, 0, 9, 28);
    MarketOffer offer(
      String id,
      String species,
      String entity,
      double value, {
      bool main = true,
      MarketPeriod period = MarketPeriod.fullGame,
      MarketComparator comparator = MarketComparator.over,
    }) => MarketOffer(
      id: id,
      source: 'draftkings',
      mainLine: main,
      definition: MarketDefinition(
        gameId: leadGameId,
        family: species == 'TOTAL' ? MarketFamily.total : MarketFamily.spread,
        period: period,
        entity: entity,
        subject: entity,
        species: species,
        comparator: comparator,
        line: value,
      ),
    );
    final offers = [
      offer('spread', 'SPREAD', 'H', 2.5),
      offer('total', 'TOTAL', 'G', 42.5),
      offer('under', 'TOTAL', 'G', 42.5, comparator: MarketComparator.under),
      offer('alternate', 'SPREAD', 'H', 6.5, main: false),
      offer('half', 'SPREAD', 'H', 1.5, period: MarketPeriod.firstHalf),
    ];
    final catalog = MarketCatalog(
      gameId: leadGameId,
      revision: 'r1',
      asOf: at,
      offers: offers,
      quotes: [
        for (final o in offers)
          MarketQuote(
            id: 'q-${o.id}',
            offerId: o.id,
            source: o.source,
            american: -110,
            quotedAt: at,
            status: MarketQuoteStatus.active,
          ),
      ],
    );
    expect(catalog.mainLines, [
      line('SPREAD', 'H', 2.5),
      line('TOTAL', 'G', 42.5),
    ]);
  });

  test('DEN at KC asks at its saved 42.5 and DraftKings’ KC −2.5', () async {
    rememberPulledLines();
    final b = await leadBundle();
    expect(b.questionLabel(ExplorerQuestion.over), 'Total over 42.5');
    expect(b.questionLabel(ExplorerQuestion.homeBySeven), 'KC by 3+');
    expect(GameCardRead(b).questionLabel(ExplorerQuestion.over), 'Over 42.5');
    expect(b.countFor(ExplorerQuestion.over), 3370);
    expect(b.countFor(ExplorerQuestion.homeBySeven), 3363);
    final spread = MarketDefinition.forQuestion(b, ExplorerQuestion.homeBySeven)!;
    expect(spread.entity, 'H');
    expect(spread.line, 2.5);
    expect(spread.label, 'KC −2.5');
    expect(
      LineWords.source(b.lines.total),
      'The forecast’s own saved line',
    );
    expect(
      LineWords.source(b.lines.margin),
      'DraftKings main line, 5 minutes before kickoff',
    );
    expect(LineWords.bookSource(b.lines.total), isNull);
  });

  test('ARI at LAC asks LAC by 9 or more at DraftKings’ LAC −8.5', () async {
    rememberPulledLines();
    final b = await testExplorerRepository().load('2026_01_ARI_LAC');
    expect(b.questionLabel(ExplorerQuestion.over), 'Total over 46.5');
    expect(b.questionLabel(ExplorerQuestion.homeBySeven), 'LAC by 9+');
    expect(
      LineWords.source(b.lines.margin),
      'DraftKings main line, 4 minutes before kickoff',
    );
  });

  test('without a spread the margin question is withdrawn everywhere', () async {
    final b = await leadBundle();
    expect(b.asks(ExplorerQuestion.homeBySeven), isFalse);
    expect(b.asks(ExplorerQuestion.over), isTrue);
    expect(b.leadQuestion, ExplorerQuestion.homeWin);
    expect(
      MarketDefinition.forQuestion(b, ExplorerQuestion.homeBySeven),
      isNull,
    );
    expect(b.questionLabel(ExplorerQuestion.homeBySeven), 'Spread');
    expect(b.countFor(ExplorerQuestion.homeBySeven), 0);
    expect(b.questionLine(ExplorerQuestion.homeBySeven), isNull);
    // The total never falls back to a number the forecast did not save.
    expect(b.questionLine(ExplorerQuestion.over), b.sourceLine);
  });
}
