import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:quantlay/features/explorer/explorer_bundle.dart';

const marginalGameId = '2026_04_TEN_BAL';
const marginalPredictionId =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

/// The independently published schedule identity, without population refs.
ExplorerMember marginalPublishedMember() => ExplorerMember.scheduled(
  ScheduleGame.fromJson({
    'gameId': marginalGameId,
    'season': 2026,
    'week': 4,
    'away': {'code': 'TEN', 'name': 'Tennessee'},
    'home': {'code': 'BAL', 'name': 'Baltimore'},
    'kickoff': '2026-10-04T17:00:00Z',
    'stadium': 'M&T Bank Stadium',
  }),
  currentMatchup: true,
);

Map<String, dynamic> marginalFixture({bool book = false}) {
  Map<String, dynamic> range(double n) => {
    'middle': n,
    'likely': [n - 2, n + 2],
    'range': [n - 4, n + 4],
  };
  final result = <String, dynamic>{
    'object': 'QuantlayGameForecastV2',
    'gameId': marginalGameId,
    'season': 2026,
    'week': 4,
    'away': 'TEN',
    'home': 'BAL',
    'horizon': 'fullGame',
    'forecastDigest': marginalPredictionId,
    'propsCount': 3,
    'source': {
      'kind': 'tensorlens_marginal',
      'predictionId': marginalPredictionId,
      'nativeArtifactSha256': 'b' * 64,
      'completionReceiptSha256': 'c' * 64,
      'computedAtNs': '1791700291819596299',
      'forecastTime': null,
      'sourceAvailabilityStatus': 'retrospective_original_times_unverified',
      'modelRevision': 'trained:test',
      'bundleId': 'tl-${'d' * 64}',
      'runtimeReleaseId': 'tl-${'e' * 64}',
      'calibrated': false,
      'productionQualified': false,
      'nativeRows': 21,
      'horizonRows': 3,
    },
    'capabilities': {
      'jointDistribution': false,
      'conditionalOutcomes': false,
      'marginalReadouts': true,
      'marketPricing': false,
      'observedUpdates': false,
    },
    'game': {
      'win': {'TEN': 47.0, 'BAL': 51.0},
      'tie': 2.0,
      'overtime': 12.0,
      'firstScore': {'TEN': 49.0, 'BAL': 56.0},
      'scoreMiddle': {'TEN': 19.5, 'BAL': 20.5},
      'total': range(41),
      'margin': null,
      'scripts': [],
      'tipping': [],
      'edges': [],
      'featured': [],
      'board': null,
    },
    'teams': {
      for (final side in ['TEN', 'BAL'])
        side: {
          'team': side,
          'name': side == 'TEN' ? 'Titans' : 'Ravens',
          'vs': side == 'TEN' ? 'BAL' : 'TEN',
          'points': range(20),
          'touchdowns': range(3),
          'plays': null,
          'passPer100': null,
          'carries': null,
          'targets': null,
          'rates': {},
          'watch': [],
        },
    },
    'players': {
      'player-1': {
        'id': 'player-1',
        'name': 'Test Quarterback',
        'team': 'BAL',
        'position': 'QB',
        'nodeId': 'player:player-1',
      },
    },
    'props': [
      {
        'id': 'passing_yards:player-1',
        'target': 'passing_yards',
        'stat': 'PASS_YARDS',
        'playerId': 'player-1',
        'range': range(219),
        'probability': null,
        'source': {
          'ordinal': 0,
          'status': 'available',
          'trainingSupport': 32,
          'rangeProjection': 'none',
        },
      },
      {
        'id': 'anytime_touchdown:player-1',
        'target': 'anytime_touchdown',
        'stat': 'ANYTIME_TD',
        'playerId': 'player-1',
        'range': null,
        'probability': 0.0,
        'source': {
          'ordinal': 1,
          'status': 'available',
          'trainingSupport': 32,
          'rangeProjection': 'none',
        },
      },
      {
        'id': 'last_touchdown:player-1',
        'target': 'last_touchdown',
        'stat': 'LAST_TD',
        'playerId': 'player-1',
        'range': null,
        'probability': null,
        'source': {
          'ordinal': 2,
          'status': 'unavailable_single_training_class',
          'trainingSupport': 32,
          'rangeProjection': 'none',
        },
      },
    ],
    'record': null,
    'gaps': [],
    'availability': {'population': 'not_part_of_v2'},
    'methods': {
      'probabilityCodes': {
        'cdf': 'linear_quantile_cdf_with_lattice_midpoints_v1',
        'lattice': 'declared_stat_lattice',
      },
    },
  };
  if (book) {
    (result['source'] as Map)['book'] = {
      'sha256': 'f' * 64,
      'asOf': '2026-10-04T16:50:03.107Z',
      'revision': 'fixture-book',
      'sourceTimeRelation': 'unknown',
    };
    final prop = (result['props'] as List).first as Map;
    Map<String, dynamic> value(double n, String method) => {
      'value': n,
      'lower': n,
      'upper': n,
      'status': 'available',
      'method': method,
    };
    prop.addAll(<String, dynamic>{
      'line': 213.5,
      'books': 2,
      'booksOf': 6,
      'lean': {'side': 'over', 'per100': 52.0, 'over': 52.0, 'under': 48.0},
      'lineDetails': {
        'offerOrdinals': [1, 2],
        'over': value(.52, 'cdf'),
        'under': value(.48, 'cdf'),
        'push': value(0, 'lattice'),
      },
    });
  }
  return result;
}

class MarginalFixtureAssets extends CachingAssetBundle {
  /// [lines] is the summary's line coverage, `{players, props}`, as the
  /// publisher writes it into `propsRef`; none, as before it counted them.
  MarginalFixtureAssets({
    Map<String, dynamic>? full,
    bool summary = true,
    Map<String, int>? lines,
  }) {
    final body = full ?? marginalFixture();
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(body)));
    final digest = sha256.convert(bytes).toString();
    final small = Map<String, dynamic>.from(body);
    if (summary) {
      small['props'] = [];
      small['propsRef'] = {
        'path': '${marginalGameId}_props.json',
        'sha256': digest,
        'bytes': bytes.length,
        'forecastDigest': body['forecastDigest'],
        'horizon': body['horizon'],
        'propsCount': body['propsCount'],
        'lines': ?lines,
      };
      values['assets/reading/${marginalGameId}_props.json'] = bytes;
    }
    final selected = Uint8List.fromList(utf8.encode(jsonEncode(small)));
    values['assets/reading/$marginalGameId.json'] = selected;
    json('assets/reading/index.json', {
      'object': 'QuantlayGameReadingIndexV1',
      'games': [
        {
          'gameId': marginalGameId,
          'week': 4,
          'path': '$marginalGameId.json',
          'sha256': sha256.convert(selected).toString(),
          'forecastDigest': body['forecastDigest'],
          'horizon': body['horizon'],
          'sourceKind': 'tensorlens_marginal',
          'object': 'QuantlayGameForecastV2',
          'propsCount': body['propsCount'],
        },
      ],
    });
  }
  final values = <String, Uint8List>{};
  final requests = <String>[];
  Future<void> Function(String)? beforeRead;
  void json(String key, Object value) {
    values[key] = Uint8List.fromList(utf8.encode(jsonEncode(value)));
    evict(key);
  }

  @override
  Future<ByteData> load(String key) async {
    requests.add(key);
    await beforeRead?.call(key);
    final value = values[key];
    if (value == null) throw FlutterError('Missing test asset: $key');
    return ByteData.sublistView(value);
  }
}
