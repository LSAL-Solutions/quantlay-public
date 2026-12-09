import 'dart:convert';

import '../explorer/explorer_bundle.dart';
import '../explorer/odds.dart';

enum MarketFamily { winner, spread, total, teamTotal, player, touchdown }

enum MarketPeriod {
  fullGame,
  regulation,
  firstHalf,
  q1,
  q2,
  q3,
  q4,
  secondHalf,
  overtime,
  throughQ3,
}

enum MarketJoin { all, any, without }

enum MarketComparator { over, under, atLeast, atMost, equals, wins }

enum MarketSettlement { booleanQuestion, pushAtLine, tiePush }

enum MarketQuoteStatus { active, suspended, withdrawn }

enum MarketOutcome { win, loss, push, voided, unknown }

String periodLabel(MarketPeriod period) => switch (period) {
  MarketPeriod.fullGame => 'Full game · including OT',
  MarketPeriod.regulation => 'Regulation',
  MarketPeriod.firstHalf => 'First half',
  MarketPeriod.secondHalf => 'Second half',
  MarketPeriod.overtime => 'Overtime',
  MarketPeriod.q1 => 'First quarter',
  MarketPeriod.q2 => 'Second quarter',
  MarketPeriod.q3 => 'Third quarter',
  MarketPeriod.q4 => 'Fourth quarter',
  MarketPeriod.throughQ3 => 'Through the third quarter',
};
String familyLabel(MarketFamily family) => switch (family) {
  MarketFamily.winner => 'Winner',
  MarketFamily.spread => 'Spread',
  MarketFamily.total => 'Total',
  MarketFamily.teamTotal => 'Team total',
  MarketFamily.player => 'Player stat',
  MarketFamily.touchdown => 'Touchdowns',
};
String comparatorLabel(MarketComparator comparator) => switch (comparator) {
  MarketComparator.over => 'Over',
  MarketComparator.under => 'Under',
  MarketComparator.atLeast => 'At least',
  MarketComparator.atMost => 'At most',
  MarketComparator.equals => 'Exactly',
  MarketComparator.wins => 'Wins',
};
String measureLabel(String species) => switch (species) {
  'TOTAL' || 'TEAM_TOTAL' => 'Points',
  'MONEYLINE' || 'SPREAD' => 'Score margin',
  'OVERTIME' => 'Overtime',
  'TOTAL_ODD' => 'Odd total',
  'BOTH_SCORE' => 'Both teams score',
  'EXACT_SCORE' => 'Exact score',
  'HALF_FULL' => 'Halftime and full time',
  'FIRST_SCORE' => 'Scores first',
  'LAST_SCORE' => 'Scores last',
  'TOUCHDOWNS' => 'Touchdowns',
  'TOUCHDOWN_YARDS' => 'Touchdown yards',
  'LONGEST_TOUCHDOWN' => 'Longest touchdown',
  'RECEIVING_YARDS' => 'Receiving yards',
  'RECEPTIONS' => 'Receptions',
  'RUSH_YARDS' => 'Rushing yards',
  'PASS_YARDS' => 'Passing yards',
  'ANYTIME_TD' => 'Recorded scorer indicator',
  'FIRST_TD' => 'First touchdown',
  'LAST_TD' => 'Last touchdown',
  'PASS_ATTEMPTS' => 'Pass attempts',
  'COMPLETIONS' => 'Completions',
  'PASS_TOUCHDOWNS' => 'Passing touchdowns',
  'INTERCEPTIONS' => 'Interceptions thrown',
  'LONGEST_COMPLETION' => 'Longest completion',
  'RUSH_ATTEMPTS' => 'Rush attempts',
  'LONGEST_RUSH' => 'Longest rush',
  'LONGEST_RECEPTION' => 'Longest reception',
  'PASS_RUSH_YARDS' => 'Passing and rushing yards',
  'RUSH_RECEIVING_YARDS' => 'Rushing and receiving yards',
  'PASS_RUSH_RECEIVING_YARDS' => 'Passing, rushing and receiving yards',
  'FIELD_GOALS' => 'Field goals made',
  'EXTRA_POINTS' => 'Extra points made',
  'KICKING_POINTS' => 'Kicking points',
  'SACKS' => 'Sacks',
  _ => species.replaceAll('_', ' ').toLowerCase(),
};

/// A game- or team-level entity: the game, the home side or the away side.
bool teamEntity(String entity) => const {'G', 'H', 'A'}.contains(entity);

/// The family a species belongs to. Every surface that turns a species into a
/// family reads this one table, so a catalog offer, an archived reference and
/// a custom question agree on where a market lives.
MarketFamily familyOfSpecies(String species, String entity) =>
    switch (species) {
      'TOTAL' ||
      'OVERTIME' ||
      'TOTAL_ODD' ||
      'BOTH_SCORE' => MarketFamily.total,
      'TEAM_TOTAL' => MarketFamily.teamTotal,
      'SPREAD' => MarketFamily.spread,
      'MONEYLINE' ||
      'EXACT_SCORE' ||
      'HALF_FULL' ||
      'FIRST_SCORE' ||
      'LAST_SCORE' => MarketFamily.winner,
      'TOUCHDOWNS' ||
      'TOUCHDOWN_YARDS' ||
      'LONGEST_TOUCHDOWN' when teamEntity(entity) => MarketFamily.total,
      'ANYTIME_TD' ||
      'TOUCHDOWNS' ||
      'FIRST_TD' ||
      'LAST_TD' => MarketFamily.touchdown,
      _ => MarketFamily.player,
    };

/// Player yardage sums, priced from the population's own component measures.
const summedSpecies = {
  'PASS_RUSH_YARDS': ['PASS_YARDS', 'RUSH_YARDS'],
  'RUSH_RECEIVING_YARDS': ['RUSH_YARDS', 'RECEIVING_YARDS'],
  'PASS_RUSH_RECEIVING_YARDS': ['PASS_YARDS', 'RUSH_YARDS', 'RECEIVING_YARDS'],
};

/// The exact score is one integer per path: home × 1000 + away.
int exactScoreCode(int home, int away) => home * 1000 + away;

/// Halftime and full time as one integer per path: the halftime state in the
/// tens, the full-time state in the units; 1 home ahead, 2 away ahead, 0 tie.
int halfFullCode(int halfMargin, int finalMargin) =>
    _leadState(halfMargin) * 10 + _leadState(finalMargin);
int _leadState(int margin) => margin > 0
    ? 1
    : margin < 0
    ? 2
    : 0;
String marketNumber(num value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toString();

/// Exact event definition; display wording is never an identity or settlement.
class MarketDefinition {
  const MarketDefinition({
    required this.gameId,
    required this.family,
    required this.period,
    required this.entity,
    required this.subject,
    required this.species,
    required this.comparator,
    this.line,
    this.settlement = MarketSettlement.booleanQuestion,
    this.participation = 'fixed_personnel',
    this.rules = 'custom_question_v1',
  });
  factory MarketDefinition.fromJson(Map<String, dynamic> j) => MarketDefinition(
    gameId: j['gameId'] as String,
    family: MarketFamily.values.byName(j['family'] as String),
    period: MarketPeriod.values.byName(j['period'] as String),
    entity: j['entity'] as String,
    subject: j['subject'] as String,
    species: j['species'] as String,
    comparator: MarketComparator.values.byName(j['comparator'] as String),
    line: (j['line'] as num?)?.toDouble(),
    settlement: MarketSettlement.values.byName(j['settlement'] as String),
    participation: j['participation'] as String,
    rules: j['rules'] as String,
  );
  final String gameId, entity, subject, species, participation, rules;
  final MarketFamily family;
  final MarketPeriod period;
  final MarketComparator comparator;
  final MarketSettlement settlement;
  final double? line;
  String get measureKey => '$species:$entity';
  // A definition is immutable, so its identity is encoded once and kept on
  // the object: the ladder and the rows compare identities in loops.
  static final _identities = Expando<String>('MarketDefinition.identity');
  static final _ladderIdentities = Expando<String>(
    'MarketDefinition.ladderIdentity',
  );
  String get identity => _identities[this] ??= jsonEncode([
    gameId,
    family.name,
    period.name,
    entity,
    species,
    comparator.name,
    line,
    settlement.name,
    participation,
    rules,
  ]);
  // Excludes only the threshold; incompatible settlements never share a ladder.
  String get ladderIdentity => _ladderIdentities[this] ??= jsonEncode([
    gameId,
    family.name,
    period.name,
    entity,
    species,
    comparator.name,
    settlement.name,
    participation,
    rules,
  ]);
  MarketDefinition at(double value) => MarketDefinition(
    gameId: gameId,
    family: family,
    period: period,
    entity: entity,
    subject: subject,
    species: species,
    comparator: comparator,
    line: value,
    settlement: settlement,
    participation: participation,
    rules: rules,
  );
  MarketDefinition during(MarketPeriod value) => MarketDefinition(
    gameId: gameId,
    family: family,
    period: value,
    entity: entity,
    subject: subject,
    species: species,
    comparator: comparator,
    line: line,
    settlement: settlement,
    participation: participation,
    rules: rules,
  );
  Map<String, dynamic> toJson() => {
    'gameId': gameId,
    'family': family.name,
    'period': period.name,
    'entity': entity,
    'subject': subject,
    'species': species,
    'comparator': comparator.name,
    'line': line,
    'settlement': settlement.name,
    'participation': participation,
    'rules': rules,
  };
  String get label {
    final threshold = marketNumber(line ?? 0);
    final condition = switch (comparator) {
      MarketComparator.atLeast => '$threshold+',
      MarketComparator.atMost => '$threshold or fewer',
      MarketComparator.wins => 'wins',
      _ => '${comparatorLabel(comparator).toLowerCase()} $threshold',
    };
    if (species == 'OVERTIME' &&
        comparator == MarketComparator.atLeast &&
        line == 1) {
      return 'Overtime';
    }
    final no = comparator == MarketComparator.under;
    final main = switch (species) {
      'TOTAL_ODD' => no ? 'Total even' : 'Total odd',
      'BOTH_SCORE' => no ? 'Both teams score · no' : 'Both teams score',
      'EXACT_SCORE' => 'Exact score · $subject',
      'HALF_FULL' => 'Halftime / full time · $subject',
      'FIRST_SCORE' => '$subject scores first',
      'LAST_SCORE' => '$subject scores last',
      'FIRST_TD' => '$subject · first touchdown',
      'LAST_TD' => '$subject · last touchdown',
      _ => switch (family) {
        MarketFamily.winner => '$subject wins',
        MarketFamily.spread when comparator == MarketComparator.over =>
          '$subject ${(line ?? 0) >= 0 ? '−' : '+'}${marketNumber((line ?? 0).abs())}',
        MarketFamily.spread
            when comparator == MarketComparator.equals && line == 0 =>
          'Tie',
        MarketFamily.total when species == 'TOTAL' => 'Total $condition',
        MarketFamily.total => '${measureLabel(species)} $condition',
        MarketFamily.teamTotal => '$subject total $condition',
        _ => '$subject · ${measureLabel(species).toLowerCase()} · $condition',
      },
    };
    return period == MarketPeriod.fullGame
        ? main
        : '$main · ${periodLabel(period)}';
  }

  bool matches(num value) => switch (comparator) {
    MarketComparator.over => value > line!,
    MarketComparator.under => value < line!,
    MarketComparator.atLeast => value >= line!,
    MarketComparator.atMost => value <= line!,
    MarketComparator.equals => value == line!,
    MarketComparator.wins => value > 0,
  };
  MarketOutcome evaluate(num? value) {
    if (value == null) return MarketOutcome.unknown;
    if ((settlement == MarketSettlement.pushAtLine && value == line) ||
        (settlement == MarketSettlement.tiePush && value == 0)) {
      return MarketOutcome.push;
    }
    return matches(value) ? MarketOutcome.win : MarketOutcome.loss;
  }

  /// A quick question as its exact event, at the game's own line
  /// (GameLines): the total over the game's total line, the favourite past
  /// its spread, as the book writes it (KC −2.5). Null when the game has no
  /// line for [q]: the question is withdrawn, never asked at a default. All
  /// games asks nothing.
  static MarketDefinition? forQuestion(GameIdentity b, ExplorerQuestion q) {
    final lines = b.lines;
    return switch (q) {
      ExplorerQuestion.all => null,
      ExplorerQuestion.awayWin || ExplorerQuestion.homeWin => MarketDefinition(
        gameId: b.member.gameId,
        family: MarketFamily.winner,
        period: MarketPeriod.fullGame,
        entity: q == ExplorerQuestion.awayWin ? 'A' : 'H',
        subject: q == ExplorerQuestion.awayWin ? b.awayCode : b.homeCode,
        species: 'MONEYLINE',
        comparator: MarketComparator.wins,
      ),
      ExplorerQuestion.over => switch (lines.total) {
        final t? => MarketDefinition(
          gameId: b.member.gameId,
          family: MarketFamily.total,
          period: MarketPeriod.fullGame,
          entity: 'G',
          subject: 'Game',
          species: 'TOTAL',
          comparator: MarketComparator.over,
          line: t.value,
        ),
        null => null,
      },
      ExplorerQuestion.homeBySeven => switch (lines.margin) {
        final m? => MarketDefinition(
          gameId: b.member.gameId,
          family: MarketFamily.spread,
          period: MarketPeriod.fullGame,
          entity: m.side,
          subject: m.home ? b.homeCode : b.awayCode,
          species: 'SPREAD',
          comparator: MarketComparator.over,
          line: m.value,
        ),
        null => null,
      },
    };
  }

  /// The full game's total points as a measure: the column a chart bins.
  /// It carries no line; a measure asks nothing.
  static MarketDefinition totalMeasure(GameIdentity b) => MarketDefinition(
    gameId: b.member.gameId,
    family: MarketFamily.total,
    period: MarketPeriod.fullGame,
    entity: 'G',
    subject: 'Game',
    species: 'TOTAL',
    comparator: MarketComparator.over,
  );

  /// The home side's final margin as a measure, with no line.
  static MarketDefinition marginMeasure(GameIdentity b) => MarketDefinition(
    gameId: b.member.gameId,
    family: MarketFamily.spread,
    period: MarketPeriod.fullGame,
    entity: 'H',
    subject: b.homeCode,
    species: 'SPREAD',
    comparator: MarketComparator.over,
  );
}

class MarketOffer {
  const MarketOffer({
    required this.id,
    required this.definition,
    required this.source,
    this.mainLine = false,
  });
  factory MarketOffer.fromJson(Map<String, dynamic> j) => MarketOffer(
    id: j['id'] as String,
    source: j['source'] as String,
    definition: MarketDefinition.fromJson(
      j['definition'] as Map<String, dynamic>,
    ),
    mainLine: j['mainLine'] == true,
  );
  final String id, source;
  final MarketDefinition definition;
  final bool mainLine;
}

class MarketQuote {
  const MarketQuote({
    required this.id,
    required this.offerId,
    required this.source,
    required this.american,
    required this.quotedAt,
    required this.status,
  });
  factory MarketQuote.fromJson(Map<String, dynamic> j) => _checked(
    MarketQuote(
      id: j['id'] as String,
      offerId: j['offerId'] as String,
      source: j['source'] as String,
      american: j['american'] as int,
      quotedAt: DateTime.parse(j['quotedAt'] as String),
      status: MarketQuoteStatus.values.byName(j['status'] as String),
    ),
  );
  // Both forms of a catalog admit a quote by this one test.
  static MarketQuote _checked(MarketQuote value) {
    if (!validAmericanOdds(value.american) ||
        value.id.isEmpty ||
        value.source.isEmpty) {
      throw const FormatException('Incomplete market quote.');
    }
    return value;
  }
  final String id, offerId, source;
  final int american;
  final DateTime quotedAt;
  final MarketQuoteStatus status;
  double get impliedChance =>
      american > 0 ? 100 / (american + 100) : -american / (-american + 100);
}

/// Identity supplied by the odds feeder's canonical team-roster join. It
/// authorizes a name/team/position, not a forecast or a participation claim.
class MarketPlayerIdentity {
  const MarketPlayerIdentity({
    required this.name,
    required this.team,
    this.position,
  });
  factory MarketPlayerIdentity.fromJson(Map<String, dynamic> j) =>
      MarketPlayerIdentity(
        name: j['name'] as String,
        team: j['team'] as String,
        position: j['position'] as String?,
      );
  final String name, team;
  final String? position;
}

class MarketCatalog {
  MarketCatalog({
    required this.gameId,
    required this.revision,
    required this.asOf,
    required List<MarketOffer> offers,
    required List<MarketQuote> quotes,
    Map<String, MarketPlayerIdentity> playerIdentities = const {},
  }) : playerIdentities = Map.unmodifiable(playerIdentities),
       offers = List.unmodifiable(offers),
       quotes = List.unmodifiable(quotes) {
    final offerSources = {for (final o in offers) (o.id, o.source)};
    final teams = gameId.split('_').skip(2).toSet();
    if (playerIdentities.entries.any(
      (e) =>
          !RegExp(r'^00-\d+$').hasMatch(e.key) ||
          e.value.name.trim().isEmpty ||
          !teams.contains(e.value.team),
    )) {
      throw const FormatException(
        'Market player identity is outside this game.',
      );
    }
    if (revision.isEmpty ||
        offers.any(
          (o) =>
              o.definition.gameId != gameId || o.id.isEmpty || o.source.isEmpty,
        ) ||
        offers.map((o) => o.id).toSet().length != offers.length ||
        quotes.map((q) => q.id).toSet().length != quotes.length ||
        quotes.any(
          (q) =>
              !offerSources.contains((q.offerId, q.source)) ||
              q.quotedAt.isAfter(asOf),
        )) {
      throw const FormatException('Market catalog identities do not agree.');
    }
  }
  factory MarketCatalog.fromJson(Map<String, dynamic> j) => MarketCatalog(
    gameId: j['gameId'] as String,
    revision: j['revision'] as String,
    asOf: DateTime.parse(j['asOf'] as String),
    offers: (j['offers'] as List)
        .map((v) => MarketOffer.fromJson(v as Map<String, dynamic>))
        .toList(),
    quotes: (j['quotes'] as List)
        .map((v) => MarketQuote.fromJson(v as Map<String, dynamic>))
        .toList(),
    playerIdentities: _identitiesFrom(j['playerIdentities']),
  );

  /// The feed's compact form of the same catalog (`?form=compact`,
  /// compactCatalog in scripts/feed_server.mjs): every string once in a
  /// table, each distinct definition once and shared by the offers that carry
  /// it, ids rebuilt from their tails, columns in place of objects. It reads
  /// to the catalog [MarketCatalog.fromJson] reads from the full form, in the
  /// same order and through the same checks, from about a tenth of the text:
  /// a phone reads every book's prices under its decode limit.
  factory MarketCatalog.fromCompactJson(Map<String, dynamic> j) {
    if (j['object'] != compactObject) {
      throw const FormatException('Not a compact market catalog.');
    }
    final strings = (j['strings'] as List).cast<String>();
    // A column is one value per row, or the one value every row shares.
    Object? at(Object? column, int i) => column is List ? column[i] : column;
    String text(Object? column, int i) => strings[at(column, i) as int];
    final d = j['definitions'] as Map<String, dynamic>;
    final definitions = <MarketDefinition>[
      for (var i = 0; i < (d['n'] as int); i++)
        MarketDefinition(
          gameId: text(d['gameId'], i),
          family: MarketFamily.values.byName(text(d['family'], i)),
          period: MarketPeriod.values.byName(text(d['period'], i)),
          entity: text(d['entity'], i),
          subject: text(d['subject'], i),
          species: text(d['species'], i),
          comparator: MarketComparator.values.byName(text(d['comparator'], i)),
          line: (at(d['line'], i) as num?)?.toDouble(),
          settlement: MarketSettlement.values.byName(text(d['settlement'], i)),
          participation: text(d['participation'], i),
          rules: text(d['rules'], i),
        ),
    ];
    // An offer's id is `<source>:<tail>`, the tail its definition's; a
    // catalog that breaks the convention carries its ids whole.
    final o = j['offers'] as Map<String, dynamic>;
    final offerIds = o['id'] as List?;
    final offerTails = d['tail'] as String?;
    final offerWidth = d['tailWidth'] as int? ?? 0;
    final offers = <MarketOffer>[];
    for (var i = 0, definition = 0; i < (o['n'] as int); i++) {
      definition += at(o['definition'], i) as int;
      final source = text(o['source'], i);
      offers.add(
        MarketOffer(
          id:
              offerIds?[i] as String? ??
              '$source:${offerTails!.substring(definition * offerWidth, (definition + 1) * offerWidth)}',
          source: source,
          definition: definitions[definition],
          mainLine: at(o['mainLine'], i) == 1,
        ),
      );
    }
    // A quote's id is `<offerId>:<tail>`; its offer and book are its offer's.
    final q = j['quotes'] as Map<String, dynamic>;
    final quoteIds = q['id'] as List?;
    final quoteTails = q['tail'] as String?;
    final quoteWidth = q['tailWidth'] as int? ?? 0;
    final stamps = <int, DateTime>{};
    final quotes = <MarketQuote>[];
    for (var i = 0, offer = 0; i < (q['n'] as int); i++) {
      offer += at(q['offer'], i) as int;
      final of = offers[offer];
      final stamp = at(q['quotedAt'], i) as int;
      quotes.add(
        MarketQuote._checked(
          MarketQuote(
            id:
                quoteIds?[i] as String? ??
                '${of.id}:${quoteTails!.substring(i * quoteWidth, (i + 1) * quoteWidth)}',
            offerId: of.id,
            source: of.source,
            american: at(q['american'], i) as int,
            quotedAt: stamps[stamp] ??= DateTime.parse(strings[stamp]),
            status: MarketQuoteStatus.values.byName(text(q['status'], i)),
          ),
        ),
      );
    }
    return MarketCatalog(
      gameId: j['gameId'] as String,
      revision: j['revision'] as String,
      asOf: DateTime.parse(j['asOf'] as String),
      offers: offers,
      quotes: quotes,
      playerIdentities: _identitiesFrom(j['playerIdentities']),
    );
  }

  /// A catalog body as the feed sends it: the compact form when it names
  /// itself, the full form otherwise (a feed from before the compact form).
  factory MarketCatalog.fromFeedJson(Map<String, dynamic> j) =>
      j['object'] == compactObject
      ? MarketCatalog.fromCompactJson(j)
      : MarketCatalog.fromJson(j);
  static const compactObject = 'QuantlayMarketCatalogCompactV1';

  static Map<String, MarketPlayerIdentity> _identitiesFrom(Object? value) => {
    for (final e in (value as Map<String, dynamic>? ?? {}).entries)
      e.key: MarketPlayerIdentity.fromJson(e.value as Map<String, dynamic>),
  };
  final String gameId, revision;
  final DateTime asOf;
  final List<MarketOffer> offers;
  final List<MarketQuote> quotes;
  final Map<String, MarketPlayerIdentity> playerIdentities;

  /// Offers and quotes by identity, built once per catalog.
  MarketCatalogIndex get index => MarketCatalogIndex.of(this);

  /// The main lines each book quotes for the game's quick questions, as the
  /// line resolver reads them (GameLines): the full-game total and each
  /// side's spread from the offers a book marks as its main line, one per
  /// quote, so the resolver can take the newest before kickoff.
  List<BookLine> get mainLines {
    final index = this.index;
    return [
      for (final offer in offers)
        if (offer.definition case final d
            when offer.mainLine &&
                d.period == MarketPeriod.fullGame &&
                d.comparator == MarketComparator.over &&
                d.line != null &&
                ((d.species == 'TOTAL' && d.entity == 'G') ||
                    (d.species == 'SPREAD' &&
                        (d.entity == 'H' || d.entity == 'A'))))
          for (final quote in index.quotesFor(offer.id, source: offer.source))
            if (quote.status != MarketQuoteStatus.withdrawn)
              BookLine(
                book: offer.source,
                species: d.species,
                entity: d.entity,
                line: d.line!,
                quotedAt: quote.quotedAt,
              ),
    ];
  }
}

/// Offers grouped by identity and quotes grouped by offer, newest first, so
/// the ladder and the market rows look prices up instead of scanning the
/// catalog per step. Each group keeps the catalog's own order and is sorted
/// with the same comparison the scans used, so the results are identical.
class MarketCatalogIndex {
  MarketCatalogIndex(MarketCatalog catalog) {
    for (final offer in catalog.offers) {
      (offersByEntity[offer.definition.entity] ??= []).add(offer);
      (offersByLadder[offer.definition.ladderIdentity] ??= []).add(offer);
      (offersByIdentity[offer.definition.identity] ??= []).add(offer);
    }
    for (final quote in catalog.quotes) {
      (_quotesByOffer[quote.offerId] ??= []).add(quote);
      (_quotesByOfferSource[_sourceKey(quote.offerId, quote.source)] ??= [])
          .add(quote);
    }
    for (final list in _quotesByOffer.values) {
      list.sort(_newestFirst);
    }
    for (final list in _quotesByOfferSource.values) {
      list.sort(_newestFirst);
    }
  }
  final offersByEntity = <String, List<MarketOffer>>{};
  final offersByLadder = <String, List<MarketOffer>>{};
  final offersByIdentity = <String, List<MarketOffer>>{};
  final _quotesByOffer = <String, List<MarketQuote>>{};
  final _quotesByOfferSource = <String, List<MarketQuote>>{};
  static int _newestFirst(MarketQuote a, MarketQuote b) =>
      b.quotedAt.compareTo(a.quotedAt);
  static String _sourceKey(String offerId, String source) =>
      '$offerId\u0000$source';

  /// The quotes for an offer, newest first; for one source when given.
  List<MarketQuote> quotesFor(String offerId, {String? source}) =>
      (source == null
          ? _quotesByOffer[offerId]
          : _quotesByOfferSource[_sourceKey(offerId, source)]) ??
      const [];

  static final _indices = Expando<MarketCatalogIndex>('MarketCatalog.index');
  static MarketCatalogIndex of(MarketCatalog catalog) =>
      _indices[catalog] ??= MarketCatalogIndex(catalog);
}

class MarketClause {
  const MarketClause({
    required this.id,
    required this.definition,
    this.offer,
    this.quote,
  });
  final String id;
  final MarketDefinition definition;
  final MarketOffer? offer;
  final MarketQuote? quote;
  bool get custom => offer == null;
  static final _identities = Expando<String>('MarketClause.identity');
  String get identity =>
      _identities[this] ??= '${definition.identity}|${offer?.id}|${quote?.id}';
}

class MarketQuery {
  MarketQuery({
    required this.snapshotKey,
    required this.revision,
    required List<MarketClause> clauses,
    this.join = MarketJoin.all,
    this.population,
    this.displayLabel,
  }) : clauses = List.unmodifiable(clauses) {
    if (clauses.map((c) => c.id).toSet().length != clauses.length) {
      throw const FormatException('Condition row IDs must be unique.');
    }
    if (join == MarketJoin.without && clauses.length != 2) {
      throw const FormatException('Without needs two questions.');
    }
    if (population != null &&
        (population!.population != null ||
            population!.snapshotKey != snapshotKey)) {
      throw const FormatException(
        'A view can use one parent from the same forecast.',
      );
    }
  }
  final String snapshotKey;
  final int revision;
  final List<MarketClause> clauses;
  final MarketJoin join;
  final MarketQuery? population;
  final String? displayLabel;
  String get connector => switch (join) {
    MarketJoin.all => 'AND',
    MarketJoin.any => 'OR',
    MarketJoin.without => 'WITHOUT',
  };
  // Every field the key reads is final, so it is built once per query.
  late final String contentKey =
      '${population == null ? '' : 'AMONG(${population!.contentKey}) '}'
      '${clauses.map((c) => '${c.id}:${c.identity}').join(' $connector ')}';
  String get label =>
      displayLabel ??
      '${population == null ? '' : 'Among ${population!.label}: '}'
          '${clauses.isEmpty ? 'All games' : clauses.map((c) => c.definition.label).join(' ${connector.toLowerCase()} ')}';
  String get mode => switch (join) {
    MarketJoin.all => 'ALL',
    MarketJoin.any => 'ANY',
    MarketJoin.without => 'WITHOUT',
  };
}
