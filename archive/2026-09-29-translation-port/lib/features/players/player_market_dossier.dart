import 'player_posted_lines.dart';
import '../markets/market_contract.dart';

import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';

import '../workspace/workspace_data.dart';
import '../../platform/main_thread_decode.dart';

/// A probability published in the linked dossier, not a frequency calculated
/// from the path drawing sample or the current page's filter.
class PlayerDossierLine {
  PlayerDossierLine(this.raw, {this.posted}) {
    for (final key in ['quantlayProbability', 'marketProbability']) {
      final v = raw[key];
      if (v != null && (v is! num || !v.isFinite || v < 0 || v > 1)) {
        throw const FormatException('Invalid dossier probability.');
      }
    }
    if (posted == null &&
        (raw['sourceSha256'] is! String || raw['sourcePointer'] is! String)) {
      throw const FormatException('Missing dossier receipt.');
    }
  }
  final Map<String, dynamic> raw;
  final PlayerPostedLine? posted;
  factory PlayerDossierLine.fromPosted(PlayerPostedLine line) =>
      PlayerDossierLine({
        'entity': line.definition.entity,
        'species': line.definition.species,
        'line': line.definition.line,
        'side': line.definition.species == 'ANYTIME_TD'
            ? 'Yes'
            : line.definition.comparator == MarketComparator.under
            ? 'Under'
            : 'Over',
        'quantlayProbability': null,
        'marketProbability': line.quote.impliedChance,
      }, posted: line);
  String get species => raw['species'] as String;
  String get side => raw['side'] as String;
  num? get line => raw['line'] as num?;
  double? get quantlay => (raw['quantlayProbability'] as num?)?.toDouble();
  double? get market => (raw['marketProbability'] as num?)?.toDouble();
  String get receipt => [
    if (raw['sourceSha256'] != null)
      '${raw['sourcePath']}#${raw['sourcePointer']} · ${raw['sourceSha256']}',
    if (posted != null) posted!.receipt,
  ].join('\n');
  String get boundary => species == 'ANYTIME_TD'
      ? (side.toLowerCase() == 'yes' ? 'Anytime' : 'No touchdown')
      : '$side ${line ?? '—'}';
  static Future<List<PlayerDossierLine>> load(
    AssetBundle assets,
    WorkspaceFacts facts,
    WorkspacePlayer player,
  ) async {
    if (facts.companion case final companion?) {
      return [
        for (final row in await companion.dossier(player.id))
          PlayerDossierLine(Map<String, dynamic>.from(row as Map)),
      ];
    }
    final index = decodeJson(
      await assets.loadString('assets/homepage/player_markets_index.json'),
    ) as Map;
    if (index['object'] != 'QuantlayPlayerMarketDossiersIndexV1' ||
        index['path'] != 'player_markets.json') {
      throw const FormatException('Unknown player market dossier index.');
    }
    final data = await assets.load('assets/homepage/player_markets.json');
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if (sha256.convert(bytes).toString() != index['sha256']) {
      throw const FormatException('Player market receipt changed.');
    }
    final j = decodeJson(utf8.decode(bytes)) as Map;
    if (j['object'] != 'QuantlayPlayerMarketDossiersV1') {
      throw const FormatException('Unknown market dossier.');
    }
    final game = (j['games'] as List)
        .where(
          (g) =>
              g['gameId'] == facts.bundle.member.gameId &&
              g['forecastDigest'] == facts.bundle.member.digest,
        )
        .singleOrNull;
    if (game == null) return const [];
    final rows = [
      for (final row in (game['lines'] as List))
        if (row['entity'] == player.id)
          PlayerDossierLine(row as Map<String, dynamic>),
    ];
    const order = [
      'RECEPTIONS',
      'RECEIVING_YARDS',
      'RUSH_YARDS',
      'PASS_YARDS',
      'ANYTIME_TD',
    ];
    rows.sort(
      (a, b) => order.indexOf(a.species).compareTo(order.indexOf(b.species)),
    );
    return List.unmodifiable(rows);
  }
}
