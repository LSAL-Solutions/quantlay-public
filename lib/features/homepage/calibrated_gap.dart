import 'dart:math' as math;

import '../markets/market_question_label.dart';
import '../markets/market_probability.dart';

import '../explorer/explorer_bundle.dart';
import '../explorer/explorer_repository.dart';
import '../markets/market_contract.dart';
import '../markets/market_population.dart';
import 'home_analysis.dart';

/// Calibration here is the historical market-outcome distribution conditioned
/// on one saved state and one measurement, not a global forecast-accuracy score.
class GapCalibration {
  GapCalibration({
    required this.source,
    required this.stateKey,
    required this.marketKey,
    required List<int> values,
    this.digest = '',
    this.lower = .1,
    this.upper = .9,
    this.isMock = false,
  }) : values = List.unmodifiable([...values]..sort()) {
    if (source.trim().isEmpty ||
        stateKey.isEmpty ||
        marketKey.isEmpty ||
        values.isEmpty ||
        !lower.isFinite ||
        !upper.isFinite ||
        lower < 0 ||
        upper > 1 ||
        lower >= upper) {
      throw const FormatException(
        'Incomplete state-conditioned market history.',
      );
    }
  }
  factory GapCalibration.fromJson(Map<String, dynamic> j) => GapCalibration(
    source: j['source'] as String,
    stateKey: j['stateKey'] as String,
    marketKey: j['marketKey'] as String,
    digest: j['sha256'] as String? ?? '',
    values: (j['values'] as List).cast<int>(),
    lower: (j['lowerPercentile'] as num?)?.toDouble() ?? .1,
    upper: (j['upperPercentile'] as num?)?.toDouble() ?? .9,
    isMock: j['sampleData'] == true,
  );
  final String source, digest, stateKey, marketKey;
  final double lower, upper;
  final List<int> values;
  final bool isMock;
  bool covers(MarketDefinition d, ExplorerBundle b) =>
      stateKey == b.snapshotKey && marketKey == d.ladderIdentity;
  double percentileOf(num line) =>
      values.where((v) => v <= line).length / values.length;
  int valueAt(double p) => values[math.max(0, (p * values.length).ceil() - 1)];
  int get low => valueAt(lower);
  int get high => valueAt(upper);
  int get sampleCount => values.length;
  String get bandLabel => 'P${(lower * 100).round()}–P${(upper * 100).round()}';
}

bool _digest(String s) => RegExp(r'^[a-f0-9]{64}$').hasMatch(s);

/// Evaluated from the entire retained population, never the drawn path sample.
class CalibratedGap {
  const CalibratedGap({
    required this.bundle,
    required this.definition,
    required this.quote,
    required this.calibration,
    required this.count,
    required this.denominator,
    required this.percentile,
    required this.values,
    this.fairPriceChance,
  });
  final ExplorerBundle bundle;
  final MarketDefinition definition;
  final MarketQuote quote;
  final GapCalibration calibration;
  final int count, denominator;
  final double percentile;
  final List<int> values;
  final double? fairPriceChance;
  double get priceChance => fairPriceChance ?? quote.impliedChance;
  bool get marginRemoved => fairPriceChance != null;
  bool get isMock => calibration.isMock;
  double get chance => count / denominator;
  double get gapPoints => (chance - priceChance) * 100;
  bool get inBand =>
      percentile >= calibration.lower && percentile <= calibration.upper;
  String get gapLabel =>
      '${gapPoints >= 0 ? '+' : '−'}${gapPoints.abs().toStringAsFixed(1)} points';
  String get percentileContext =>
      definition.family == MarketFamily.player ||
          definition.family == MarketFamily.touchdown
      ? 'of ${definition.subject}’s range in this state’s history'
      : 'of this line’s history in this saved state';
  String get percentileLabel => 'P${(percentile * 100).round()}';
  String get sentence =>
      '${marketQuestionClaim(definition)} in ${(chance * 100).round()} of '
      '100 saved simulations. The ${isMock ? 'sample' : 'quoted'} price implies '
      '${(priceChance * 100).round()} in 100.';
}

/// Every surviving game has exactly one representative. Exclude the tails
/// BEFORE taking a game's best market, then rank absolute disagreements.
class CalibratedGapSlate {
  CalibratedGapSlate({
    required this.season,
    required this.week,
    required this.asOf,
    required this.validUntil,
    required this.source,
    required this.digest,
    required this.gamesReviewed,
    required this.marketsReviewed,
    required this.unavailableMarkets,
    required List<CalibratedGap> candidates,
    bool isMock = false,
    this.onlyGame,
  }) : candidates = List.unmodifiable(candidates),
       isMock = isMock || candidates.any((c) => c.isMock),
       tails = List.unmodifiable(candidates.where((c) => !c.inBand)),
       shortlist = _shortlist(candidates);
  final int season, week, gamesReviewed, marketsReviewed, unavailableMarkets;
  final DateTime asOf, validUntil;
  final String source, digest;
  final bool isMock;

  /// The one game this slate compared (a phone's game page), or null when it
  /// compared every game of the week. A one-game slate's winner, shortlist,
  /// tails and counts are that game's alone, never the week's.
  final String? onlyGame;
  final List<CalibratedGap> candidates, tails, shortlist;
  CalibratedGap? get winner => shortlist.firstOrNull;
  bool currentAt(DateTime now) =>
      isMock || (!now.isBefore(asOf) && now.isBefore(validUntil));
  int get widerTails => winner == null
      ? tails.length
      : tails.where((c) => c.gapPoints.abs() > winner!.gapPoints.abs()).length;

  static List<CalibratedGap> _shortlist(List<CalibratedGap> candidates) {
    final ordered = candidates.where((c) => c.inBand).toList()
      ..sort((a, b) {
        final gap = b.gapPoints.abs().compareTo(a.gapPoints.abs());
        if (gap != 0) return gap;
        final game = a.bundle.member.gameId.compareTo(b.bundle.member.gameId);
        return game != 0
            ? game
            : a.definition.identity.compareTo(b.definition.identity);
      });
    final seen = <String>{};
    return List.unmodifiable(
      ordered.where((c) => seen.add(c.bundle.member.gameId)),
    );
  }
}

/// Optional state-conditioned history and exact-market quotes. A homepage
/// payload without a calibrated-gap entry has no slate: no sample is built in
/// its place.
///
/// [onlyGame] compares that one game. Every game's row is still checked, so a
/// report the whole week's read refuses is refused here too, but no other
/// game's saved forecast or population is read. [held] is the population the
/// page already holds for that game, read for the saved game it shows; the
/// comparison then reads neither of its own. A read whose owner has let it go
/// ([released]) stops at its next step with no slate.
Future<CalibratedGapSlate?> loadCalibratedGapSlate(
  HomepageRepository home,
  ExplorerRepository explorer, {
  DateTime? now,
  String? onlyGame,
  MarketPopulation? held,
  bool Function()? released,
}) async {
  final only = onlyGame ?? held?.bundle.member.gameId;
  if (held != null && held.bundle.member.gameId != only) {
    throw ArgumentError.value(onlyGame, 'onlyGame', 'is not the held game');
  }
  bool stop() => released?.call() ?? false;
  final raw = (await home.load())['calibratedGap'];
  if (raw == null || stop()) return null;
  final j = raw as Map<String, dynamic>;
  final asOf = DateTime.parse(j['asOf'] as String);
  final validUntil = DateTime.parse(j['validUntil'] as String);
  final clock = now ?? DateTime.now();
  if (j['object'] != 'QuantlayWeeklyStateGapV1' ||
      (j['source'] as String).trim().isEmpty ||
      !_digest(j['sha256'] as String) ||
      !validUntil.isAfter(asOf)) {
    throw const FormatException('Invalid calibrated-gap report.');
  }
  if (clock.isBefore(asOf) || !clock.isBefore(validUntil)) return null;
  final members = (await explorer.catalog())
      .where((m) => m.season == j['season'] && m.week == j['week'])
      .toList();
  if (stop()) return null;
  final rows = (j['games'] as List).cast<Map<String, dynamic>>();
  final ids = rows.map((r) => r['gameId']).toSet();
  if (members.isEmpty ||
      rows.length != members.length ||
      ids.length != rows.length ||
      members.any((m) => !ids.contains(m.gameId))) {
    throw const FormatException('The weekly market slate is incomplete.');
  }
  final populations = MarketPopulationRepository(assets: explorer.assets);
  final candidates = <CalibratedGap>[];
  var reviewed = 0, unavailable = 0, compared = 0;
  for (final row in rows) {
    final member = members.singleWhere((m) => m.gameId == row['gameId']);
    if (row['forecastDigest'] != member.digest) {
      throw const FormatException(
        'Market comparison has a different forecast.',
      );
    }
    final catalog = MarketCatalog.fromJson(
      row['catalog'] as Map<String, dynamic>,
    );
    if (catalog.gameId != member.gameId || catalog.asOf != asOf) {
      throw const FormatException(
        'Market catalog has a different game or date.',
      );
    }
    final proof = (row['calibration'] as List)
        .map((p) => GapCalibration.fromJson(p as Map<String, dynamic>))
        .toList();
    // Quotes are refreshed at the report's as-of time. The import declares a
    // freshness limit rather than silently treating an old quote as live.
    final freshFor = Duration(seconds: row['quoteFreshForSeconds'] as int);
    if (freshFor <= Duration.zero || validUntil.isAfter(asOf.add(freshFor))) {
      throw const FormatException('Quote freshness does not cover the report.');
    }
    // Every row is checked above; a one-game read goes on with its own game
    // alone, and never reads another game's forecast or population. A held
    // population answers only for the report's own forecast of the game.
    if (only != null && member.gameId != only) continue;
    if (held != null && held.bundle.member.digest != member.digest) continue;
    if (stop()) return null;
    compared++;
    final b =
        held?.bundle ??
        await explorer.load(member.gameId, expectedDigest: member.digest);
    // Avoid loading the large full-population asset when no quote can qualify.
    final offers = <String, (MarketDefinition, MarketQuote)>{};
    for (final offer in catalog.offers) {
      final history =
          catalog.quotes.where((q) => q.offerId == offer.id).toList()
            ..sort((a, b) => b.quotedAt.compareTo(a.quotedAt));
      if (history.isEmpty) continue;
      final q = history.first;
      // A newer suspension/withdrawal supersedes an earlier active quote.
      if (q.status != MarketQuoteStatus.active ||
          q.quotedAt.isBefore(asOf.subtract(freshFor)) ||
          validUntil.isAfter(q.quotedAt.add(freshFor))) {
        continue;
      }
      final previous = offers[offer.definition.identity];
      if (previous == null ||
          q.impliedChance < previous.$2.impliedChance ||
          (q.impliedChance == previous.$2.impliedChance &&
              q.quotedAt.isAfter(previous.$2.quotedAt))) {
        offers[offer.definition.identity] = (offer.definition, q);
      }
    }
    reviewed += catalog.offers.map((o) => o.definition.identity).toSet().length;
    unavailable +=
        catalog.offers.map((o) => o.definition.identity).toSet().length -
        offers.length;
    if (offers.isEmpty) continue;
    final p = held ?? await populations.load(b);
    if (stop()) return null;
    for (final (d, q) in offers.values) {
      final bands = proof.where((e) => e.covers(d, b)).toList();
      if (bands.length != 1 || p.unavailable(d) != null) {
        unavailable++;
        continue;
      }
      final values = <int>[];
      var count = 0, invalid = false;
      for (var i = 0; i < b.populationCount; i++) {
        final v = p.value(d, i), outcome = d.evaluate(p.value(d, i));
        // Pushes are not losses; a binary price cannot stand in for them.
        if (v == null ||
            !{MarketOutcome.win, MarketOutcome.loss}.contains(outcome)) {
          invalid = true;
          break;
        }
        values.add(v);
        if (outcome == MarketOutcome.win) count++;
      }
      if (invalid) {
        unavailable++;
        continue;
      }
      values.sort();
      final line = d.line ?? 0;
      // The market line's rank is in this state's historical reference, not
      // the forecast population used for the independent probability count.
      final rank = bands.single.percentileOf(line);
      final comparisonPrice = quotedProbability(d, q, offers.values);
      candidates.add(
        CalibratedGap(
          bundle: b,
          definition: d,
          quote: q,
          calibration: bands.single,
          count: count,
          denominator: values.length,
          percentile: rank,
          fairPriceChance: comparisonPrice.marginRemoved
              ? comparisonPrice.chance
              : null,
          values: List.unmodifiable(values),
        ),
      );
    }
  }
  return CalibratedGapSlate(
    season: j['season'] as int,
    week: j['week'] as int,
    asOf: asOf,
    validUntil: validUntil,
    source: j['source'] as String,
    digest: j['sha256'] as String,
    gamesReviewed: only == null ? rows.length : compared,
    marketsReviewed: reviewed,
    unavailableMarkets: unavailable,
    candidates: candidates,
    onlyGame: only,
  );
}
