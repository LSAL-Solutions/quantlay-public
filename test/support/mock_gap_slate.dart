import 'dart:convert';
import 'dart:math' as math;

import 'package:quantlay/features/explorer/explorer_bundle.dart';
import 'package:quantlay/features/explorer/explorer_repository.dart';
import 'package:quantlay/features/homepage/calibrated_gap.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/markets/market_question_label.dart';

// The product no longer builds a sample slate when the homepage payload has
// no calibrated-gap entry. Tests keep this deterministic fixture to exercise
// the comparison treatment, the rail and the sample labels.

/// Illustrative local data requested for the treatment. Forecast counts remain
/// real; historical cohorts and quotes are deterministic, visibly marked mocks.
Future<CalibratedGapSlate> mockStateGapSlate(
  ExplorerRepository explorer,
) async {
  final catalog = await explorer.catalog();
  final base =
      catalog.where((m) => m.gameId == leadGameId).firstOrNull ?? catalog.first;
  final members = catalog.where(
    (m) => m.week == base.week && m.season == base.season,
  );
  final candidates = <CalibratedGap>[];
  final summaries = jsonDecode(
    utf8.decode(
      (await explorer.assets.load('assets/markets/questions.json')).buffer
          .asUint8List(),
    ),
  ) as Map<String, dynamic>;
  if (summaries['object'] != 'QuantlayArchivedQuestionMarginalsV1') {
    throw const FormatException('Unknown archived question summaries.');
  }
  const weights = [
    1,
    2,
    3,
    5,
    8,
    12,
    18,
    24,
    29,
    32,
    29,
    24,
    18,
    12,
    8,
    5,
    3,
    2,
    1,
  ];
  const prices = [100, 115, 135, 160, 185, 210];
  for (final m in members) {
    final b = await explorer.load(m.gameId, expectedDigest: m.digest);
    final definitions = <String, (MarketDefinition, List<int>)>{};
    for (final q in [
      ExplorerQuestion.over,
      ExplorerQuestion.homeBySeven,
      ExplorerQuestion.homeWin,
      ExplorerQuestion.awayWin,
    ]) {
      // Each quick question at the game's own line; one it has no line for
      // is not asked, so it has no sample either.
      final d = MarketDefinition.forQuestion(b, q);
      if (d == null) continue;
      final total = q == ExplorerQuestion.over;
      final values = <int>[
        for (final row
            in b.distributions[total
                ? ExplorerMetric.total
                : ExplorerMetric.margin]!)
          for (var i = 0; i < row.count; i++)
            row.value * (d.entity == 'A' ? -1 : 1),
      ]..sort();
      definitions[d.identity] = (d, values);
    }
    final summary = (summaries['games'] as List)
        .cast<Map<String, dynamic>>()
        .where((g) => g['gameId'] == m.gameId)
        .firstOrNull;
    if (summary != null) {
      if (summary['forecastDigest'] != m.digest ||
          summary['N'] != b.populationCount) {
        throw const FormatException(
          'Question summary belongs to another forecast.',
        );
      }
      for (final row
          in (summary['questions'] as List).cast<Map<String, dynamic>>()) {
        final d = archivedQuestion(m.gameId, row);
        final values = <int>[
          for (final bin in row['histogram'] as List)
            for (var n = 0; n < (bin as List)[1]; n++) bin[0] as int,
        ]..sort();
        if (values.length != b.populationCount) {
          throw const FormatException('Incomplete question summary.');
        }
        definitions[d.identity] = (d, values);
      }
    }
    for (final (d, values) in definitions.values) {
      // The sample's historical distribution is separate from forecast counts.
      // It carries the sample marker through hero, finding and detail sheet.
      final seed = d.identity.codeUnits.fold<int>(
        int.parse(m.digest.substring(0, 7), radix: 16),
        (v, c) => (v * 31 + c) & 0x7fffffff,
      );
      final center = values[values.length ~/ 2];
      final spread = math.max(
        1,
        ((values[(values.length * .9).floor()] -
                    values[(values.length * .1).floor()]) /
                12)
            .round(),
      );
      final history = <int>[
        for (var i = 0; i < weights.length; i++)
          for (var n = 0; n < weights[i]; n++)
            (center + (i - 9) * spread + seed % 3 - 1).clamp(
              {'SPREAD', 'MONEYLINE'}.contains(d.species) ? -10000 : 0,
              d.species == 'ANYTIME_TD' ? 1 : 10000,
            ),
      ];
      final reference = GapCalibration(
        source: 'Sample historical market outcomes for this saved state',
        stateKey: b.snapshotKey,
        marketKey: d.ladderIdentity,
        values: history,
        isMock: true,
      );
      candidates.add(
        CalibratedGap(
          bundle: b,
          definition: d,
          quote: MarketQuote(
            id: 'sample-quote:${d.identity}',
            offerId: 'sample-offer:${d.identity}',
            source: 'Sample quote · illustrative, not a live market',
            american: prices[seed % prices.length],
            quotedAt: b.issueAt,
            status: MarketQuoteStatus.active,
          ),
          calibration: reference,
          count: values.where(d.matches).length,
          denominator: values.length,
          percentile: reference.percentileOf(d.line ?? 0),
          values: List.unmodifiable(values),
        ),
      );
    }
  }
  return CalibratedGapSlate(
    season: base.season,
    week: base.week,
    asOf: base.issueAt,
    validUntil: base.issueAt,
    source: 'Local sample · state-conditioned market comparison',
    digest: '',
    gamesReviewed: members.length,
    marketsReviewed: candidates.length,
    unavailableMarkets: 0,
    candidates: candidates,
    isMock: true,
  );
}
