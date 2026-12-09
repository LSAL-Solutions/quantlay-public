import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../platform/main_thread_decode.dart';
import '../../platform/quantlay_datastore.dart';
import 'research_presentation.dart';

export '../../platform/quantlay_datastore.dart' show QuantlayDatastore;

const researchCheckpoints = ['pregame', 'q1', 'half', 'q3', 'q4', 'final'];
const researchCheckpointLabels = {
  'pregame': 'Pregame', 'q1': 'End of Q1', 'half': 'Halftime',
  'q3': 'End of Q3', 'q4': 'End of regulation', 'final': 'Final',
};

class ResearchReport {
  ResearchReport(this.data) : presentation = data['object'] == 'QuantlayResearchReportV2'
    ? ReportPresentation(Map<String, dynamic>.from(data['presentation'] as Map), data) : null;
  final Map<String, dynamic> data;
  final ReportPresentation? presentation;
  String get headline => data['headline'] as String;
  String get dek => data['dek'] as String;
  String get cutoff => data['cutoff'] as String;
  List<Map<String, dynamic>> get sections => (data['sections'] as List)
      .map((s) => Map<String, dynamic>.from(s as Map)).toList();
  List<Map<String, dynamic>> get sources => (data['sources'] as List)
      .map((s) => Map<String, dynamic>.from(s as Map)).toList();
  List<String> get limitations => List<String>.from(data['limitations'] as List);
  List<Map<String, dynamic>> sourcesForClaims(Iterable<String> ids) {
    final sourceIds = <String>{};
    for (final c in (data['claims'] as List? ?? [])) {
      if (ids.contains(c['id'])) sourceIds.addAll(List<String>.from(c['sourceIds'] as List));
    }
    return sources.where((s) => sourceIds.contains(s['id'])).toList();
  }
  Map<String, dynamic> source(String id) => sources.firstWhere((s) => s['id'] == id);
}

/// How a view hears that a game's editions may have changed: [changed] runs once the game's topic is joined (again,
/// after a reconnect: an edition may have landed while the socket was down) and on each edition the datastore
/// announces. Returns how to stop listening.
typedef EditionWatch = Future<Future<void> Function()> Function(String gameId, void Function() changed);

/// Public delivery reads only the current editions and the selected article, from the backend (PostgREST:
/// `report_editions`, `report_articles`), and hears of new ones on the game's Realtime topic (`reports:<gameId>`).
/// It never reads a research workspace, raw tensor, or a bundled text-file report.
class ResearchReportRepository {
  /// [datastore]: another client than the page's (`QuantlayDatastore`); [hears]: another way to hear of new editions
  /// than the game's Realtime topic. Both for tests.
  ResearchReportRepository({this.datastore, this.hears});
  final Future<SupabaseClient>? datastore;
  final EditionWatch? hears;
  final _reports = <String, ResearchReport>{};

  Future<SupabaseClient> get client => datastore ?? QuantlayDatastore.client();

  Future<Map<String, dynamic>?> catalog(String gameId) async {
    if (!RegExp(r'^\d{4}_\d{2}_[A-Z]{2,3}_[A-Z]{2,3}$').hasMatch(gameId)) {
      throw const FormatException('Invalid report game.');
    }
    final rows = await (await client).from('report_editions')
        .select('checkpoint,report_id,sha256,cutoff,input_sha256,source_revision,requested_at')
        .eq('game_id', gameId)
        .timeout(const Duration(seconds: 20));
    final versions = <String, dynamic>{};
    for (final row in rows) {
      final checkpoint = row['checkpoint'];
      if (checkpoint is! String || !researchCheckpoints.contains(checkpoint)) continue;
      versions[checkpoint] = {
        'sha256': row['sha256'], 'reportId': row['report_id'], 'cutoff': row['cutoff'],
        'inputSha256': row['input_sha256'], 'sourceRevision': row['source_revision'], 'requestedAt': row['requested_at'],
      };
    }
    return versions.isEmpty ? null : versions;
  }

  Future<ResearchReport> report(String gameId, String checkpoint, Map<String, dynamic> reference) async {
    final digest = reference['sha256'];
    if (digest is! String || !RegExp(r'^[a-f0-9]{64}$').hasMatch(digest) || !researchCheckpoints.contains(checkpoint)) {
      throw const FormatException('Invalid report reference.');
    }
    final key = '$gameId|$checkpoint|$digest';
    final held = _reports[key];
    if (held != null) return held;
    final rows = await (await client).from('report_articles')
        .select('document')
        .eq('game_id', gameId)
        .eq('sha256', digest)
        .limit(1)
        .timeout(const Duration(seconds: 20));
    if (rows.isEmpty) throw StateError('Report unavailable.');
    final document = rows.first['document'];
    if (document is! String) throw const FormatException('Invalid report response.');
    final bytes = utf8.encode(document);
    if (sha256.convert(bytes).toString() != digest) {
      throw const FormatException('Report digest mismatch.');
    }
    final data = _decode(bytes, 512 * 1024);
    if (!['QuantlayResearchReportV1', 'QuantlayResearchReportV2'].contains(data['object']) || data['gameId'] != gameId ||
        data['checkpoint'] != checkpoint || data['cutoff'] != reference['cutoff'] ||
        data['inputSha256'] != reference['inputSha256'] || data['sourceRevision'] != reference['sourceRevision'] ||
        !['ready', 'limited'].contains(data['status'])) {
      throw const FormatException('Report identity mismatch.');
    }
    if (data['headline'] is! String || data['dek'] is! String || data['sections'] is! List ||
        data['sources'] is! List || data['limitations'] is! List) {
      throw const FormatException('Incomplete report.');
    }
    final result = ResearchReport(data);
    _reports[key] = result;
    while (_reports.length > 6) { _reports.remove(_reports.keys.first); }
    return result;
  }

  /// Listens for [gameId]'s editions (`EditionWatch`): the game's Realtime topic, unless the repository was given
  /// another way to hear of them.
  Future<Future<void> Function()> watch(String gameId, void Function() changed) async {
    final hears = this.hears;
    if (hears != null) return hears(gameId, changed);
    final supabase = await client;
    final channel = supabase.channel('reports:$gameId')
      ..onBroadcast(event: 'edition', callback: (_) => changed())
      ..subscribe((status, [_]) { if (status == RealtimeSubscribeStatus.subscribed) changed(); });
    return () async { await supabase.removeChannel(channel); };
  }

  Map<String, dynamic> _decode(List<int> bytes, int limit) {
    if (bytes.length > limit) throw const FormatException('Report response too large.');
    final data = decodeJson(utf8.decode(bytes), what: 'Game research report');
    if (data is! Map) throw const FormatException('Invalid report response.');
    return Map<String, dynamic>.from(data);
  }
}
