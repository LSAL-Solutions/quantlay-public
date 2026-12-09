import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quantlay/features/markets/game_market_rows.dart';
import 'package:quantlay/features/markets/market_contract.dart';
import 'package:quantlay/features/reading/game_markets.dart';
import 'package:quantlay/features/reading/game_reading.dart';
import 'package:quantlay/features/reading/prop_groups.dart';

void main() {
  final path = Platform.environment['QUANTLAY_PROPS_COUNT_PARITY'];
  test(
    'source count agrees with actual Props grouping for every category',
    () {
      final cases = jsonDecode(File(path!).readAsStringSync()) as List;
      expect(cases, isNotEmpty);
      for (final item in cases.cast<Map<String, dynamic>>()) {
        final reading = GameReading.decode(item['reading']);
        final rows = [
          for (final definition in item['definitions'] as List)
            GameMarketRow(
              definition: MarketDefinition.fromJson(definition),
              // The source has already established eligibility; counts here
              // exercise grouping, not invented prediction probabilities.
              count: 1,
              total: 1,
              values: const [],
            ),
        ];
        final filed = GameMarkets.fromRows(reading, rows);
        final counts = {
          for (final g in PropGroup.values) g.name: filed.count(g),
        };
        expect(counts, item['expected']['groups'], reason: item['name']);
        expect(
          counts.values.fold(0, (a, b) => a + b),
          item['expected']['total'],
          reason: item['name'],
        );
      }
    },
    skip: path == null
        ? 'Set QUANTLAY_PROPS_COUNT_PARITY to preserved source evidence.'
        : false,
  );
}
