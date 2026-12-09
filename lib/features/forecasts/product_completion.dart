import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

import 'product_completion_binding.dart';
import '../../platform/main_thread_decode.dart';
import '../../platform/quantlay_config.dart';

const productCompletionPolicy = 'PRODUCT_TIMELINE_COMPLETION_V1';

void _need(bool condition) {
  if (!condition) {
    throw const FormatException('Unverified run completion record.');
  }
}

class ProductRunCompletions {
  ProductRunCompletions._(this.data, this.runs);
  final Map<String, dynamic> data;
  final List<Map<String, dynamic>> runs;
  int get completed => runs.where((r) => r['status'] == 'COMPLETED').length;

  factory ProductRunCompletions.admit(Object? value, String policyHash) {
    _need(value is Map);
    final d = Map<String, dynamic>.from(value as Map);
    _need(
      d['object'] == 'ProductRunCompletionDirectoryV1' &&
          d['policyVersion'] == productCompletionPolicy &&
          d['policySha256'] == policyHash &&
          d['probabilityLawChanged'] == false &&
          d['measuredConvergencePreserved'] == true &&
          d['newSimulationPaths'] == 0 &&
          d['runs'] is List &&
          (d['runs'] as List).isNotEmpty,
    );
    final games = <String>{};
    final runs = <Map<String, dynamic>>[];
    final hash = RegExp(r'^[a-f0-9]{64}$');
    for (final raw in d['runs'] as List) {
      _need(raw is Map);
      final r = Map<String, dynamic>.from(raw as Map);
      _need(
        r['gameId'] is String &&
            RegExp(r'^\d{4}_\d{2}_[A-Z]{2,3}_[A-Z]{2,3}$')
                .hasMatch(r['gameId']) &&
            games.add(r['gameId']) &&
            r['status'] == 'COMPLETED' &&
            r['convergenceState'] == 'COMPLETED' &&
            r['statusScope'] == 'PRODUCT_TIMELINE' &&
            r['paths'] is int &&
            r['paths'] >= 0 &&
            r['resultStatus'] ==
                (r['paths'] == 0
                    ? 'NO_SEALED_POPULATION'
                    : 'VALIDATED_POPULATION') &&
            r['allRequiredConvergenceCellsPass'] is bool &&
            r['sourceValidationSha256'] is String &&
            hash.hasMatch(r['sourceValidationSha256']),
      );
      switch (r['completionReason']) {
        case 'REGISTERED_TIMELINE_REACHED':
          _need(
            r['measuredConvergenceStatus'] == 'PARTIAL_UNCONVERGED_BUDGET' &&
                r['allRequiredConvergenceCellsPass'] == false &&
                r['registeredMaximumSeconds'] is num &&
                r['registeredMaximumSeconds'].isFinite &&
                r['registeredMaximumSeconds'] > 0 &&
                r['timeBudgetAuthoritySha256'] is String &&
                hash.hasMatch(r['timeBudgetAuthoritySha256']) &&
                r['executionReceiptSha256'] is String &&
                hash.hasMatch(r['executionReceiptSha256']),
          );
        case 'MEASURED_CONVERGENCE_FINISHED':
          _need(
            r['measuredConvergenceStatus'] ==
                    'CONVERGED_PARTIAL_WORLD_BOUNDS' &&
                r['allRequiredConvergenceCellsPass'] == true &&
                r['paths'] > 0,
          );
        case 'VALIDATED_RUN_FINISHED':
          _need(
            r['paths'] > 0 &&
                r['allRequiredConvergenceCellsPass'] == false &&
                r['measuredConvergenceStatus'] ==
                    'NOT_ASSESSED_UNDER_ADAPTIVE_POLICY',
          );
        default:
          throw const FormatException('Unsupported completion reason.');
      }
      runs.add(r);
    }
    return ProductRunCompletions._(d, List.unmodifiable(runs));
  }
}

class ProductCompletionRepository {
  ProductCompletionRepository({
    Map<String, String>? binding,
    Future<Uint8List> Function(String)? read,
  }) : binding = binding ?? productCompletionBinding,
       read = read ?? _network;
  final Map<String, String> binding;
  final Future<Uint8List> Function(String) read;
  static Future<Uint8List> _network(String path) async {
    final r = await http.get(QuantlayConfig.origin.resolve('/$path'));
    if (r.statusCode != 200) {
      throw const FormatException('Run status unavailable.');
    }
    return r.bodyBytes;
  }

  Future<ProductRunCompletions> load() async {
    final bytes = await read(binding['path']!);
    _need(sha256.convert(bytes).toString() == binding['sha256']);
    return ProductRunCompletions.admit(
      decodeJson(utf8.decode(bytes)),
      binding['policySha256']!,
    );
  }
}
