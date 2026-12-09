import '../calculations/forecast_calculator.dart';
import 'game_market_rows.dart';
import 'market_contract.dart';
import 'market_population.dart';
import 'market_result.dart';

/// A conditional frequency has no price or gap. Its denominator is the
/// eligible portion of the selected population, never the drawing sample.
class ConditionalMarketReading {
  const ConditionalMarketReading(this.count, this.total, this.pushes);
  final int count, total, pushes;
  static const minimum = 200;
  bool get sufficient => total >= minimum;
  double? get chance => sufficient ? count / total : null;
}

class ConditionalMarketReadings {
  ConditionalMarketReadings(this.selected, this.rows, [this.errors = const {}]);
  final int selected;
  final Map<String, ConditionalMarketReading> rows;
  final Map<String, String> errors;
  static final _cache =
      Expando<Map<String, Future<ConditionalMarketReadings>>>();

  /// Lets go of the readings kept for [p]; the next ask counts anew.
  static void forget(MarketPopulation p) => _cache[p] = null;

  static Future<ConditionalMarketReadings> load(
    MarketPopulation population,
    List<GameMarketRow> rows,
    MarketQuery selection, {
    bool background = backgroundCalculationsEnabled,
    bool retry = false,
  }) {
    final cache = _cache[population] ??= {};
    final key =
        '${selection.contentKey}|${rows.map((r) => r.definition.identity).join('|')}';
    if (retry) cache.remove(key);
    final existing = cache[key];
    if (existing != null) return existing;
    while (cache.length >= 8) {
      cache.remove(cache.keys.first);
    }
    final future = _calculate(population, rows, selection, background)
        .catchError((Object e) {
          cache.remove(key);
          throw e;
        });
    cache[key] = future;
    return future;
  }

  static Future<ConditionalMarketReadings> _calculate(
    MarketPopulation p,
    List<GameMarketRow> rows,
    MarketQuery selection,
    bool background,
  ) async {
    MarketResult.validate(p, selection, null);
    final errors = <String, String>{
      for (final row in rows)
        if (p.unavailable(row.definition) case final String error)
          row.definition.identity: error,
    };
    final available = rows
        .where((r) => !errors.containsKey(r.definition.identity))
        .toList();
    final request = <String, dynamic>{
      'query': MarketResult.wireQuery(selection),
      'markets': available
          .map((r) => MarketResult.wireDefinition(r.definition))
          .toList(),
    };
    Map<String, dynamic>? packet;
    if (background && !ForecastCalculator.shared.unavailable) {
      try {
        packet = await ForecastCalculator.shared.calculate(
          '${p.bundle.snapshotKey}:${p.sourceSha256}',
          p.columns,
          request,
        );
      } catch (_) {
        /* Same retained data and arithmetic in the fallback. */
      }
    }
    // Yield once so a blocked worker never holds up immediate control feedback.
    if (packet == null) {
      await Future<void>.delayed(Duration.zero);
    }
    packet ??= p.calculations.calculate(request);
    final values = packet['rows'] as List;
    final readings = <String, ConditionalMarketReading>{};
    for (var i = 0; i < available.length; i++) {
      final key = available[i].definition.identity;
      if (values[i]['error'] case final String error) {
        errors[key] = error;
      } else {
        readings[key] = ConditionalMarketReading(
          values[i]['count'] as int,
          values[i]['total'] as int,
          values[i]['pushes'] as int,
        );
      }
    }
    return ConditionalMarketReadings(
      packet['selected'] as int,
      readings,
      errors,
    );
  }
}
