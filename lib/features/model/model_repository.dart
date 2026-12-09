import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../loading/saved_asset_bundle.dart';
import '../../platform/main_thread_decode.dart';

/// Independently loaded, checksum-bound records from the existing Model page.
/// Their lanes stay separate from the selected game's retained population.
class ModelRepository {
  ModelRepository({AssetBundle? assets})
    : assets = assets ?? SavedAssetBundle.of(rootBundle);
  final AssetBundle assets;
  Future<Map<String, dynamic>>? _index;
  final _records = <String, Future<ModelRecord>>{};
  Future<ModelRecord> load(String name, {bool retry = false}) {
    if (retry) {
      _records.remove(name);
      _index = null;
    }
    return _records.putIfAbsent(name, () => _load(name));
  }

  Future<ModelRecord> _load(String name) async {
    if (!const ['calibration', 'backtest', 'methodology'].contains(name)) {
      throw const FormatException('Unknown model record.');
    }
    final index = await (_index ??= assets
        .loadString('assets/model/instruments_index.json')
        .then((s) => decodeJson(s) as Map<String, dynamic>));
    if (index['object'] != 'QuantlayModelInstrumentsV1') {
      throw const FormatException('Unknown instrument index.');
    }
    final ref = index['records'][name] as Map<String, dynamic>;
    if (ref['path'] != '$name.json') {
      throw const FormatException('Unknown model source.');
    }
    final data = await assets.load('assets/model/$name.json');
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if (sha256.convert(bytes).toString() != ref['sha256']) {
      throw const FormatException('Model source changed.');
    }
    final body = decodeJson(utf8.decode(bytes)) as Map<String, dynamic>;
    if (body['object'] != ref['object']) {
      throw const FormatException('Unknown model instrument.');
    }
    return ModelRecord(body, ref);
  }
}

class ModelRecord {
  const ModelRecord(this.data, this.source);
  final Map<String, dynamic> data, source;
  CalibrationRead calibration(String key) => CalibrationRead(
    key,
    (data['species'] as Map)[key] as Map<String, dynamic>,
  );
  List<Map<String, dynamic>> get eras =>
      (data['eras'] as List).cast<Map<String, dynamic>>();
}

class CalibrationRead {
  const CalibrationRead(this.key, this.data);
  final String key;
  final Map<String, dynamic> data;
  String get label => switch (key) {
    'ml' => 'Who wins',
    'spread' => 'Spread',
    _ => 'Total points',
  };
  int get count => data['n'] as int;
  Map get operator => data['operator'] as Map;
  double get a => (operator['a'] as num).toDouble();
  double get b => (operator['b'] as num).toDouble();
  List<Map> get bins => (data['reliability']['cal'] as List).cast<Map>();
  Map get raw => data['decomposition']['raw'] as Map;
  Map get calibrated => data['decomposition']['cal'] as Map;
  String get interpretation => switch (key) {
    'ml' => 'The map widens the reads without changing their order. It does not add information.',
    'spread' => 'Every read becomes the same probability. A better scale cannot recover separation that is not there.',
    _ => 'The map pulls the reads closer to the base rate. The remaining spread is small.',
  };
}

String modelNumber(Object? value, {int places = 3}) {
  if (value == null) return 'Not recorded';
  if (value is! num) return value.toString();
  if (!value.isFinite) return 'Not recorded';
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toStringAsFixed(places).replaceFirst(RegExp(r'\.?0+$'), '');
}
