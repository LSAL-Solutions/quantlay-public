import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quantlay/features/reading/research_report.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The report datastore as the app reaches it, in this process: PostgREST's two views (`report_editions`,
/// `report_articles`) answered from what a test publishes, and the game topic's announcements, which a test sends.
class ReportsDatastoreStandIn {
  ReportsDatastoreStandIn({this.status = 200});

  /// What every request answers with; anything but 200 is an outage.
  int status;
  final requests = <Uri>[];
  final _editions = <Map<String, dynamic>>[];
  final _articles = <String, Map<String, dynamic>>{};
  final _listeners = <String, List<void Function()>>{};

  static const key = 'test-reports-key';

  /// Publishes [article] as its checkpoint's edition, the way writer.publish_game_report stores it: the JSON as
  /// served, and its sha256. Returns the sha256.
  String publish(Map<String, dynamic> article, {String requestedAt = '2026-10-11T16:00:00Z'}) {
    final document = jsonEncode(article);
    final digest = sha256.convert(utf8.encode(document)).toString();
    _editions.removeWhere((e) => e['game_id'] == article['gameId'] && e['checkpoint'] == article['checkpoint']);
    _editions.add({
      'game_id': article['gameId'], 'checkpoint': article['checkpoint'], 'report_id': 'request-$digest',
      'sha256': digest, 'cutoff': article['cutoff'], 'input_sha256': article['inputSha256'],
      'source_revision': article['sourceRevision'], 'requested_at': requestedAt,
    });
    _articles[digest] = {'game_id': article['gameId'], 'checkpoint': article['checkpoint'], 'document': document};
    return digest;
  }

  /// Serves [document] under [digest] as it is, whether or not they match (a corrupt or misfiled row).
  void store(String digest, String gameId, String checkpoint, String document) {
    _articles[digest] = {'game_id': gameId, 'checkpoint': checkpoint, 'document': document};
  }

  /// The datastore's announcement of a new edition on [gameId]'s topic.
  void announce(String gameId) {
    for (final listener in [...?_listeners[gameId]]) {
      listener();
    }
  }

  int listening(String gameId) => _listeners[gameId]?.length ?? 0;

  /// The app's client options (`QuantlayDatastore`). PostgREST's client retries a 503 (a busy server) a few times
  /// first, so an outage here is the 502 nginx answers with PostgREST down.
  late final SupabaseClient client = SupabaseClient('https://quantlay.example', key,
      httpClient: MockClient(_answer), accessToken: () async => key,
      postgrestOptions: QuantlayDatastore.postgrestOptions, authOptions: QuantlayDatastore.authOptions);

  ResearchReportRepository repository() => ResearchReportRepository(
        datastore: Future.value(client),
        hears: (gameId, changed) async {
          _listeners.putIfAbsent(gameId, () => []).add(changed);
          changed();  // joined: an edition may have landed before
          return () async { _listeners[gameId]?.remove(changed); };
        },
      );

  Future<http.Response> _answer(http.Request request) async {
    requests.add(request.url);
    // A real client's response carries its request; PostgREST's client reads it.
    http.Response answer(String body, int code) => http.Response(body, code, request: request,
        headers: {'content-type': 'application/json; charset=utf-8'});
    if (status != 200) return answer('{"message": "unavailable"}', status);
    if (request.headers['Authorization'] != 'Bearer $key' || request.headers['apikey'] != key) {
      return answer('{"message": "JWT invalid"}', 401);
    }
    if (request.headers['Accept-Profile'] != 'api') {  // PostgREST serves only the api schema (PGRST106)
      return answer('{"code": "PGRST106", "message": "Invalid schema: ${request.headers['Accept-Profile']}"}', 406);
    }
    final filters = request.url.queryParameters;
    bool matches(Map<String, dynamic> row) => filters.entries
        .where((f) => f.value.startsWith('eq.'))
        .every((f) => '${row[f.key]}' == f.value.substring(3));
    final rows = switch (request.url.path) {
      '/rest/v1/report_editions' => _editions.where(matches).toList(),
      '/rest/v1/report_articles' => [
          for (final entry in _articles.entries)
            if (matches({...entry.value, 'sha256': entry.key})) {'document': entry.value['document']},
        ],
      _ => null,
    };
    if (rows == null) return answer('{"message": "not found"}', 404);
    return answer(jsonEncode(rows), 200);
  }
}
