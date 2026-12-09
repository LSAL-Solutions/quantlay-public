import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'current_forecast_binding.dart';
import '../../platform/main_thread_decode.dart';
import '../../platform/quantlay_config.dart';

const worldMassKeys = [
  'exactly_represented_completed_world_mass',
  'represented_active_or_stopped_mass',
  'overtime_regime_unmodeled_mass',
  'quarantined_unresolved_world_mass',
];
const adaptiveForecastContract =
    'ADAPTIVE_RANGE_READ_PARTIAL_WORLD_PUBLICATION_CONTRACT_V1';
const adaptiveForecastRanges = [
  'LOWER_OPEN_TAIL',
  'CENTRAL_RANGE',
  'UPPER_OPEN_TAIL',
];
const adaptiveForecastReads = [
  'LAW',
  'HOME_WIN',
  'AWAY_WIN',
  'TIE',
  'FINAL_MARGIN_CDF',
  'TOTAL_CDF',
];
const _tolerance = 2e-12;
final _hash = RegExp(r'^[a-f0-9]{64}$');
final _game = RegExp(r'^[0-9]{4}_[0-9]{2}_[A-Z]{2,3}_[A-Z]{2,3}$');
final _file = RegExp(
  r'^full_world_v1/[a-f0-9]{64}/(?:index|[0-9]{4}_[0-9]{2}_[A-Z]{2,3}_[A-Z]{2,3})\.json$',
);

void _require(bool condition, String reason) {
  if (!condition) throw FormatException('Forecast admission: $reason');
}

bool _close(Object? a, num b) =>
    a is num && a.isFinite && (a - b).abs() <= _tolerance;
bool _probability(Object? v) =>
    v is num && v.isFinite && v >= -_tolerance && v <= 1 + _tolerance;
bool _digest(Object? v) => v is String && _hash.hasMatch(v);
bool _count(Object? v) => v is int && v >= 0;

Map<String, dynamic> _map(Object? value) {
  _require(value is Map, 'expected a record');
  return Map<String, dynamic>.from(value as Map);
}

Map<String, dynamic> admitForecastDirectory(Object? value) {
  final d = _map(value);
  _require(
    d['object'] == 'PartialGameWorldDirectoryV1' &&
        _digest(d['generation']) &&
        d['completeSubsetRenormalized'] == false,
    'directory identity',
  );
  final members = d['worlds'];
  _require(members is List && members.isNotEmpty, 'empty directory');
  final games = <String>{};
  for (final item in members as List) {
    final m = _map(item), game = m['gameId'], generation = m['generation'];
    _require(
      game is String &&
          _game.hasMatch(game) &&
          games.add(game) &&
          _digest(generation) &&
          _digest(m['sha256']) &&
          _count(m['N']) &&
          m['N'] > 0 &&
          m['worldRef'] == 'partial-world:$generation:$game' &&
          m['path'] == 'full_world_v1/$generation/$game.json' &&
          DateTime.tryParse(m['issueAt'] ?? '') != null,
      'directory member',
    );
  }
  return d;
}

class CurrentForecast {
  CurrentForecast._(this.data);
  final Map<String, dynamic> data;
  String get gameId => data['gameId'];
  String get away => gameId.split('_')[2];
  String get home => gameId.split('_')[3];
  DateTime get issue => DateTime.parse(data['issueAt']);
  int get paths => data['N'];
  bool get adaptive => data['contract'] == adaptiveForecastContract;
  int get completePaths => data['completeRepresentativePaths'];
  int get partialPaths => data['partialRepresentativePaths'];
  double get represented =>
      (data['worldMass'][worldMassKeys[0]] as num).toDouble();
  double get unresolved => 1 - represented;
  Map get moneyline => data['settlement']['eventBounds']['moneyline'];
  List get support => data['conditioning']['openingSupportControls'];

  static CurrentForecast admit(Object? value, Map<String, dynamic> member) {
    final d = _map(value);
    _require(
      d['object'] == 'PartialGameWorldPopulationV1' &&
          ((d['contract'] ==
                      'FULL_WORLD_PARTIAL_POPULATION_PUBLICATION_CONTRACT_V1' &&
                  d['N'] == 8192) ||
              (d['contract'] == adaptiveForecastContract &&
                  _count(d['N']) &&
                  d['N'] >= 8192)) &&
          d['populationFullyAccounted'] == true &&
          d['complete'] == null,
      'population contract',
    );
    for (final key in ['gameId', 'worldRef', 'generation', 'N', 'issueAt']) {
      _require(d[key] == member[key], 'mixed generation');
    }
    _require(DateTime.tryParse(d['issueAt'] ?? '') != null, 'issue time');
    final completed = d['completeRepresentativePaths'],
        partial = d['partialRepresentativePaths'];
    _require(
      _count(completed) && _count(partial) && completed + partial == d['N'],
      'missing original paths',
    );
    final mass = _map(d['worldMass']);
    _require(worldMassKeys.every((k) => _probability(mass[k])), 'world mass');
    _require(
      _close(worldMassKeys.fold<num>(0, (sum, k) => sum + (mass[k] as num)), 1),
      'mass conservation',
    );
    final exact = mass[worldMassKeys[0]] as num, unknown = 1 - exact;
    if (d['contract'] == adaptiveForecastContract) {
      admitAdaptiveConvergence(d, unknown);
    }
    final settlement = _map(d['settlement']);
    _require(
      d['completeWorldProbabilityAvailable'] == (unknown == 0) &&
          settlement['kind'] == 'PROBABILITY_INTERVALS' &&
          settlement['denominator'] == 'ORIGINAL_POPULATION_WORLD_MASS' &&
          settlement['completeSubsetRenormalized'] == false &&
          _close(settlement['uncertainWorldMass'], unknown),
      'subset normalization',
    );
    final bounds = _map(settlement['eventBounds']);
    _require(
      bounds.keys.toSet().containsAll([
            'home_score',
            'away_score',
            'total',
            'margin',
            'moneyline',
          ]) &&
          bounds.length == 5,
      'settlement scope',
    );
    final ml = _map(bounds['moneyline']);
    _require(
      ml.keys.toSet().containsAll(['home_win', 'away_win', 'tie']) &&
          ml.length == 3,
      'moneyline species',
    );
    final rows = <dynamic>[...ml.values];
    for (final key in ['home_score', 'away_score', 'total', 'margin']) {
      final values = bounds[key];
      _require(values is List && values.isNotEmpty, 'threshold support');
      rows.addAll(values as List);
    }
    for (final row in rows) {
      final b = _map(row);
      _require(
        _probability(b['lower']) &&
            _probability(b['upper']) &&
            b['lower'] <= b['upper'] &&
            b['normalized'] == false &&
            b['normalization'] == 'ORIGINAL_POPULATION_WORLD_MASS' &&
            _close(b['exact_observable_mass'], exact) &&
            _close(b['uncertain_mass'], unknown) &&
            _close((b['upper'] as num) - (b['lower'] as num), unknown),
        'probability bounds',
      );
    }
    _require(
      _close(
        ml.values.fold<num>(0, (sum, b) => sum + (b['lower'] as num)),
        exact,
      ),
      'moneyline known mass',
    );
    final source = _map(d['source']);
    _require(
      [
        'programSha256',
        'populationSha256',
        'donorPolicySha256',
        'initializerSha256',
        'conditioningCellsSha256',
      ].every((k) => _digest(source[k])),
      'source lineage',
    );
    final c = _map(d['conditioning']);
    _require(
      c['donorScope'] ==
              'ACTUAL_OFFENSE_OFFENSIVE_HISTORY_OR_ACTUAL_DEFENSE_DEFENSIVE_HISTORY' &&
          c['sparseEmpiricalSupportAllowed'] == true &&
          c['sourcePacketsPreserved'] == true &&
          c['supportCensusScope'] ==
              'DECLARED_OPENING_CONDITIONING_CELLS_BEFORE_LIVE_FOOTBALL_ADMISSION' &&
          c['openingSupportControls'] is List &&
          (c['openingSupportControls'] as List).isNotEmpty,
      'support disclosure',
    );
    for (final raw in c['openingSupportControls'] as List) {
      final row = _map(raw), counts = _map(row['observedCounts']);
      _require(
        _count(row['selectedAtoms']) &&
            row['terminalClass'] is int &&
            row['terminalClass'] >= 0 &&
            row['terminalClass'] < 9 &&
            _count(counts['independent_games']) &&
            row['belowPriorEightGameThreshold'] ==
                (counts['independent_games'] < 8),
        'sparse support',
      );
    }
    return CurrentForecast._(d);
  }
}

void admitAdaptiveConvergence(Map<String, dynamic> d, num unknown) {
  final c = _map(d['convergence']);
  _require(
    c['status'] == 'CONVERGED_PARTIAL_WORLD_BOUNDS' &&
        c['allRequiredCellsPass'] == true &&
        c['paths'] == d['N'] &&
        c['checkpoint'] == 'FINAL' &&
        c['safetyCeilingIsAcceptance'] == false &&
        c['pointProbabilitiesAdmitted'] == false &&
        c['unknownMassPreserved'] == true &&
        _close(c['identificationUncertainty'], unknown),
    'adaptive convergence disposition',
  );
  _require(
    _count(c['minimumPaths']) &&
        c['minimumPaths'] >= 8192 &&
        d['N'] >= c['minimumPaths'] &&
        _count(c['maxPaths']) &&
        d['N'] <= c['maxPaths'] &&
        _count(c['consecutivePassesRequired']) &&
        c['consecutivePassesRequired'] >= 3 &&
        c['minimumRangeEss'] is num &&
        c['minimumRangeEss'] >= 1 &&
        [
          'stabilityTolerance',
          'representedCdfTolerance',
          'cellMcHalfWidthLimit',
          'familywiseAlpha',
        ].every((k) => _probability(c[k]) && c[k] > 0 && c[k] < 1),
    'adaptive stopping policy',
  );
  _require(
    [
          'rangeVersion',
          'probabilityLawVersion',
          'stoppingPolicyVersion',
        ].every((k) => _digest(c[k])) &&
        _digest(_map(d['source'])['convergenceValidationSha256']),
    'adaptive authority',
  );
  final required = {
    for (final r in adaptiveForecastRanges)
      for (final read in adaptiveForecastReads) '$r/$read',
  };
  final declared = c['requiredCells'], matrix = _map(c['matrix']);
  _require(
    declared is List &&
        declared.length == required.length &&
        declared.toSet().containsAll(required) &&
        matrix.length == required.length &&
        matrix.keys.toSet().containsAll(required),
    'adaptive matrix completeness',
  );
  for (final key in required) {
    final cell = _map(matrix[key]);
    _require(
      cell['status'] == 'PASS' &&
          cell['this_look_pass'] == true &&
          cell['reasons'] is List &&
          (cell['reasons'] as List).isEmpty &&
          _count(cell['consecutive_passes']) &&
          cell['consecutive_passes'] >= c['consecutivePassesRequired'] &&
          cell['range_ess'] is num &&
          cell['range_ess'].isFinite &&
          cell['range_ess'] >= c['minimumRangeEss'] &&
          cell['monte_carlo_bound_applicable'] == true &&
          _probability(cell['monte_carlo_half_width']) &&
          cell['monte_carlo_half_width'] <= c['cellMcHalfWidthLimit'] &&
          _probability(cell['original_mass_bound_delta']) &&
          cell['original_mass_bound_delta'] <= c['stabilityTolerance'],
      'unconverged adaptive read',
    );
    if (key.endsWith('/LAW') || key.endsWith('_CDF')) {
      _require(
        _probability(cell['represented_conditional_cdf_delta']) &&
            cell['represented_conditional_cdf_delta'] <=
                c['representedCdfTolerance'],
        'unstable adaptive range law',
      );
    }
  }
  final ranges = _map(d['ranges']),
      bounds = _map(ranges['bounds']),
      intervals = _map(ranges['intervals']);
  _require(
    ranges['checkpoint'] == 'FINAL' &&
        ranges['coordinate'] == 'HOME_MINUS_AWAY' &&
        ranges['allOutOfRangeMassRetained'] == true &&
        bounds['lower'] is int &&
        bounds['upper'] is int &&
        bounds['lower'] <= bounds['upper'],
    'adaptive range definition',
  );
  final lower = _map(intervals['LOWER_OPEN_TAIL']),
      upper = _map(intervals['UPPER_OPEN_TAIL']);
  final central = _map(intervals['CENTRAL_RANGE']);
  _require(
    lower['lower'] == null &&
        lower['upper'] == bounds['lower'] &&
        lower['upper_inclusive'] == false &&
        upper['upper'] == null &&
        upper['lower'] == bounds['upper'] &&
        upper['lower_inclusive'] == false &&
        central['lower'] == bounds['lower'] &&
        central['upper'] == bounds['upper'] &&
        central['both_inclusive'] == true,
    'open tail mass preservation',
  );
  final cells = _map(ranges['cells']);
  var known = 0.0;
  for (final key in adaptiveForecastRanges) {
    final cell = _map(cells[key]);
    _require(
      _probability(cell['knownMass']) &&
          cell['effectiveSampleSize'] is num &&
          cell['effectiveSampleSize'] >= c['minimumRangeEss'],
      'range support',
    );
    known += (cell['knownMass'] as num).toDouble();
    final interval = cell['massBounds'];
    _require(
      interval is List &&
          interval.length == 2 &&
          _close(interval[0], cell['knownMass']) &&
          _close(interval[1], (cell['knownMass'] as num) + unknown),
      'range original mass',
    );
  }
  _require(_close(known + unknown, 1), 'range mass conservation');
}

typedef ForecastBytes = Future<Uint8List> Function(String path);

class CurrentForecastRepository {
  CurrentForecastRepository({
    Map<String, Object?>? binding,
    ForecastBytes? read,
  }) : _liveBinding = binding == null && read == null,
       binding = binding ?? currentForecastBinding,
       read = read ?? _network;
  final bool _liveBinding;
  final Map<String, Object?> binding;
  final ForecastBytes read;
  Future<List<CurrentForecast>>? _loaded;

  static Future<Uint8List> _network(String path) async {
    final response = await http.get(
      QuantlayConfig.origin.resolve('/current_forecasts/$path').replace(
        queryParameters: path == 'binding.json' ? {'refresh': '${DateTime.now().microsecondsSinceEpoch}'} : null,
      ),
    );
    if (response.statusCode != 200) {
      throw const FormatException('Forecast unavailable.');
    }
    return response.bodyBytes;
  }

  Future<Map<String, dynamic>> _bound(Object? value) async {
    final ref = _map(value);
    _require(
      ref['path'] is String &&
          _file.hasMatch(ref['path']) &&
          _digest(ref['sha256']),
      'source address',
    );
    final bytes = await read(ref['path']);
    _require(
      sha256.convert(bytes).toString() == ref['sha256'],
      'source bytes changed',
    );
    return _map(decodeJson(utf8.decode(bytes)));
  }

  Future<List<CurrentForecast>> load({bool retry = false}) {
    if (retry) _loaded = null;
    return _loaded ??= _load();
  }

  Future<List<CurrentForecast>> _load() async {
    final binding = _liveBinding ? _map(decodeJson(utf8.decode(await read('binding.json')))) : this.binding;
    _require(binding['object'] == 'PartialGameWorldBindingV1', 'binding');
    if (binding['directory'] == null) return const [];
    final d = admitForecastDirectory(await _bound(binding['directory']));
    final values = <CurrentForecast>[];
    // Bounded sequential reads: at most sixteen small probability summaries.
    for (final raw in d['worlds'] as List) {
      final member = _map(raw);
      values.add(CurrentForecast.admit(await _bound(member), member));
    }
    return List.unmodifiable(values);
  }
}
