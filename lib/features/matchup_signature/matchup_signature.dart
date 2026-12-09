import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../explorer/explorer_bundle.dart';
import '../../platform/main_thread_decode.dart';

class SignatureReference {
  SignatureReference(Map<String, dynamic> j)
    : id = j['id'] as String,
      meaning = j['meaning'] as String,
      frame = j['frameId'] as String,
      values = _values(j['values']);
  final String id, meaning, frame;
  final List<double> values;
}

class SignatureAttribution {
  SignatureAttribution(Map<String, dynamic> j)
    : axis = j['axis'] as int,
      headline = j['headline'] as String,
      explanation = j['explanation'] as String,
      method = j['method'] as String,
      records = List<String>.from(j['records'] as List);
  final int axis;
  final String headline, explanation, method;
  final List<String> records;
}

class SignatureDirection {
  SignatureDirection(Map<String, dynamic> j)
    : id = j['id'] as String,
      offense = Map<String, String>.from(j['offense'] as Map),
      defense = Map<String, String>.from(j['defense'] as Map),
      conditionedId = j['conditionedId'] as String,
      frame = j['frameId'] as String,
      values = _values(j['values']),
      radii = (j['radii'] as List?)?.map((v) => (v as num).toDouble()).toList(),
      interpretation = j['interpretation'] as String?,
      defenseValues = j['defenseBody'] == null
          ? null
          : List<double>.from(
              (j['defenseBody'] as List).map((v) => (v as num).toDouble()),
            ),
      attributions = [
        for (final a in (j['attributions'] as List? ?? []))
          SignatureAttribution(Map<String, dynamic>.from(a as Map)),
      ];
  final String id, conditionedId, frame;
  final Map<String, String> offense, defense;
  final List<double> values;
  final String? interpretation;
  final List<double>? defenseValues, radii;
  final List<SignatureAttribution> attributions;
  String get label =>
      '${offense['code']} offense vs ${defense['code']} defense';
}

List<double> _values(dynamic raw) {
  if (raw is! List) throw const FormatException('Missing shape coordinates.');
  final v = raw.map((e) => (e as num).toDouble()).toList(growable: false);
  if (v.any((e) => !e.isFinite || e <= 0 || e > 1)) {
    throw const FormatException('Invalid shape coordinates.');
  }
  return List.unmodifiable(v);
}

/// Saved inputs with their display ruler. This is explicitly NOT a native
/// tensor body or a geometry reconstructed from the sampled trajectories.
class MatchupSignature {
  MatchupSignature.fromJson(
    Map<String, dynamic> j, {
    required this.snapshotKey,
    this.sample = false,
  }) : gameId = j['gameId'] as String,
       forecastDigest = j['forecastDigest'] as String,
       worldRef = j['worldRef'] as String,
       populationRef = j['populationRef'] as String,
       generation = j['generation'] as String,
       issueAt = j['issueAt'] as String,
       inputCutoff = j['inputCutoff'] as String?,
       cutoffNote = j['inputCutoffNote'] as String,
       representation = j['representation'] as String,
       law = j['law'] as String,
       claimLimit = j['claimLimit'] as String,
       axes = [
         for (final a in j['axes'] as List) (a as Map)['label'] as String,
       ],
       frame = Map<String, dynamic>.from(j['frame'] as Map),
       reference = j['reference'] == null
           ? null
           : SignatureReference(
               Map<String, dynamic>.from(j['reference'] as Map),
             ),
       directions = [
         for (final d in j['directions'] as List)
           SignatureDirection(Map<String, dynamic>.from(d as Map)),
       ],
       sources = [
         for (final s in j['sources'] as List)
           Map<String, String>.from(s as Map),
       ] {
    if (axes.length != 9 ||
        axes.toSet().length != axes.length ||
        frame['r0'] != 4 ||
        frame['span'] != 2.6 ||
        frame['k'] != .9 ||
        directions.map((d) => d.id).toSet().length != directions.length ||
        directions.any(
          (d) =>
              d.values.length != axes.length ||
              d.radii != null &&
                  (d.radii!.length != axes.length ||
                      d.radii!.any((v) => !v.isFinite || v < 1.4 || v > 6.6)),
        ) ||
        reference != null && reference!.values.length != axes.length ||
        !sample &&
            directions.any(
              (d) => d.attributions.isNotEmpty || d.defenseValues != null,
            )) {
      throw const FormatException('Unsupported shape contract.');
    }
    for (final d in directions) {
      if ((d.values.fold<double>(0, (sum, v) => sum + v) - 1).abs() > .001 ||
          d.defenseValues != null &&
              (d.defenseValues!.length != 9 ||
                  d.defenseValues!.any(
                    (v) => !v.isFinite || v < 1.4 || v > 6.6,
                  )) ||
          d.attributions.any(
            (a) =>
                a.axis < 0 ||
                a.axis >= 9 ||
                a.records.isEmpty ||
                a.method.isEmpty,
          )) {
        throw const FormatException(
          'Invalid signature quantities or attribution.',
        );
      }
      if (compatible(d) && d.radii != null) {
        for (var i = 0; i < 9; i++) {
          if ((d.radii![i] - radius(d.values[i], reference!.values[i])).abs() >
              1e-8) {
            throw const FormatException(
              'Projection does not match the recorded common ruler.',
            );
          }
        }
      }
    }
  }
  final String snapshotKey,
      gameId,
      forecastDigest,
      worldRef,
      populationRef,
      generation,
      issueAt,
      cutoffNote,
      representation,
      law,
      claimLimit;
  final String? inputCutoff;
  final bool sample;
  final List<String> axes;
  final Map<String, dynamic> frame;
  final SignatureReference? reference;
  final List<SignatureDirection> directions;
  final List<Map<String, String>> sources;
  bool compatible(SignatureDirection d) =>
      reference != null &&
      reference!.frame == d.frame &&
      d.frame == frame['id'] &&
      reference!.values.length == d.values.length;
  bool interpretable(SignatureDirection d) =>
      d.interpretation == 'drive-ending composition' || sample;
  double delta(SignatureDirection d, int axis) =>
      d.values[axis] - reference!.values[axis];

  /// Top absolute percentage-point changes, ties resolved by source axis order.
  /// Never ranked by polygon area or rare-event ratio magnification.
  List<int> choices(SignatureDirection d) {
    if (!compatible(d) || !interpretable(d)) return const [];
    final candidates = List<int>.generate(axes.length, (i) => i)
        .where(
          (i) =>
              delta(d, i).abs() > .0000001 &&
              (d.attributions.isEmpty ||
                  d.attributions.any((a) => a.axis == i)),
        )
        .toList();
    candidates.sort((a, b) {
      // Ignore binary rounding noise in equal decimal source weights.
      final order = (delta(d, b).abs() * 1e8).round().compareTo(
        (delta(d, a).abs() * 1e8).round(),
      );
      return order == 0 ? a.compareTo(b) : order;
    });
    return candidates.take(3).toList(growable: false);
  }

  /// Bounded source ruler; every body uses exactly the same frame and scale.
  double radius(double value, double league) {
    final x = math.log(math.max(value / math.max(league, .0001), .000001)) / .9;
    final e = math.exp(2 * x.clamp(-20, 20));
    return 4 + 2.6 * ((e - 1) / (e + 1));
  }

  SignatureDirection? direction(String id) =>
      directions.where((d) => d.id == id).firstOrNull;
}

class MatchupEvidence {
  const MatchupEvidence(this.signature, this.direction, this.axis);
  final MatchupSignature signature;
  final SignatureDirection direction;
  final int? axis;
  String get snapshotKey => signature.snapshotKey;
  String get label => direction.label;
  SignatureAttribution? get attribution =>
      direction.attributions.where((a) => a.axis == axis).firstOrNull;
  String get headline =>
      attribution?.headline ??
      (axis == null
          ? 'Saved attack signature'
          : '${signature.delta(direction, axis!) < 0 ? 'Lower' : 'Higher'} ${signature.axes[axis!].toLowerCase()} weight');
  String get summary =>
      attribution?.explanation ??
      (axis == null
          ? 'This saved signature has no compatible interpreted reference comparison.'
          : '${(direction.values[axis!] * 100).toStringAsFixed(2)}% of the saved input composition, compared with ${(signature.reference!.values[axis!] * 100).toStringAsFixed(2)}% in the league reference.');
  String get provenance =>
      'Game: ${signature.gameId}\nForecast: ${signature.forecastDigest}\nWorld: ${signature.worldRef}\nPopulation: ${signature.populationRef}\nRun: ${signature.generation}\nDirection: $label\nConditioned record: ${direction.conditionedId}\nReference: ${signature.reference?.id ?? 'Unavailable'}\nSelected quantity: ${axis == null ? 'None' : signature.axes[axis!]}\n${signature.claimLimit}';
}

class MatchupSignatureRepository {
  MatchupSignatureRepository({AssetBundle? assets})
    : assets = assets ?? rootBundle;
  final AssetBundle assets;
  final _cache = <String, Future<MatchupSignature?>>{};
  Future<MatchupSignature?> load(
    ExplorerBundle bundle,
  ) => _cache.putIfAbsent(bundle.snapshotKey, () async {
    try {
      final catalog = decodeJson(
        await assets.loadString('assets/matchup_shapes/index.json'),
      ) as Map;
      if (catalog['object'] != 'QuantlayMatchupSignatureIndexV1') return null;
      final member = (catalog['games'] as List)
          .cast<Map>()
          .where(
            (m) =>
                m['gameId'] == bundle.member.gameId &&
                m['forecastDigest'] == bundle.member.digest,
          )
          .firstOrNull;
      if (member == null || member['path'] != '${bundle.member.gameId}.json') {
        return null;
      }
      final raw = await assets.load('assets/matchup_shapes/${member['path']}');
      final bytes = raw.buffer.asUint8List(
        raw.offsetInBytes,
        raw.lengthInBytes,
      );
      if (sha256.convert(bytes).toString() != member['sha256']) return null;
      final j = decodeJson(utf8.decode(bytes)) as Map<String, dynamic>;
      if (j['object'] != 'QuantlayMatchupSignatureV1' ||
          j['gameId'] != bundle.member.gameId ||
          j['forecastDigest'] != bundle.member.digest ||
          j['worldRef'] != bundle.member.worldRef ||
          j['populationRef'] != bundle.member.populationRef ||
          j['generation'] != bundle.member.generation ||
          j['sourceSha256'] != bundle.member.sourceSha256 ||
          DateTime.parse(j['issueAt'] as String) != bundle.issueAt ||
          j['season'] != bundle.season ||
          j['week'] != bundle.week) {
        return null;
      }
      final result = MatchupSignature.fromJson(
        j,
        snapshotKey: bundle.snapshotKey,
      );
      for (final d in result.directions) {
        if (!['home', 'away'].contains(d.id) ||
            d.offense['code'] !=
                (d.id == 'home' ? bundle.homeCode : bundle.awayCode) ||
            d.defense['code'] !=
                (d.id == 'home' ? bundle.awayCode : bundle.homeCode)) {
          return null;
        }
      }
      return result;
    } catch (_) {
      return null;
    }
  });
}
