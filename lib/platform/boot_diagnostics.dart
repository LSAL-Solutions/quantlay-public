import 'dart:convert';

import 'preferences_service.dart';

import 'package:http/http.dart' as http;

/// The last session's tail, carried off the device. The page (index.html)
/// writes its trail and gauge to localStorage as they happen, and when a
/// session did not end cleanly the next boot folds what it left into one
/// payload under [key]. A kill destroys memory, not localStorage, so that
/// payload is the moment before the kill. The app posts it to the feed once,
/// which keeps it beside its console; the recovery page renders the same
/// tail on the device.
class BootDiagnostics {
  BootDiagnostics({
    this._client,
    DateTime Function()? clock,
    PreferencesService? preferences,
  }) : preferences = preferences ?? const LocalPreferencesService(),
       _clock = clock ?? DateTime.now;
  static const key = 'quantlay.boot.lastSession.v1';

  /// The feed refuses a larger body, so a larger payload is cut to the
  /// recovery page's own tail before it is sent, or dropped.
  static const bodyLimit = 256 * 1024;

  /// A payload older than this is dropped unsent: the session it describes
  /// is no longer the one being investigated.
  static const keepFor = Duration(days: 7);
  static const _timeout = Duration(seconds: 12);
  final http.Client? _client;

  /// Where the last session's tail waits between boots.
  final PreferencesService preferences;
  final DateTime Function() _clock;
  bool _attempted = false;

  /// Posts the stored payload to `<endpoint>/diagnostics`, once. A 2xx
  /// answer removes the key; any other answer, or none, keeps it for the
  /// next boot. Without an endpoint nothing is posted and the key is kept.
  /// A payload this app can never send, one that is not version 1, older
  /// than [keepFor] or too large even cut down, is dropped, and one whose
  /// age cannot be read is dropped after this one attempt. No timer, no
  /// retry, and nothing thrown: a diagnostic never stops the app.
  Future<void> post(Uri? endpoint) async {
    if (_attempted) return;
    _attempted = true;
    if (endpoint == null) return;
    try {
      final raw = preferences.read(key);
      if (raw == null || raw.isEmpty) return;
      final payload = _admit(raw);
      final body = _body(payload);
      if (payload == null || body == null) {
        preferences.remove(key);
        return;
      }
      // A payload whose age cannot be read is never dropped by [keepFor],
      // so it gets this one attempt, whatever the feed answers.
      final once = payload['origin'] is! num;
      final client = _client ?? http.Client();
      try {
        final response = await client
            .post(
              endpoint.resolve('diagnostics'),
              headers: {'Content-Type': 'application/json'},
              body: body,
            )
            .timeout(_timeout);
        if (response.statusCode ~/ 100 == 2) preferences.remove(key);
      } finally {
        if (once) preferences.remove(key);
        if (_client == null) client.close();
      }
    } catch (_) {
      // The key stays for the next boot.
    }
  }

  /// The payload when it is one this app sends: version 1, with the trail
  /// and gauge arrays the page writes, and not older than [keepFor]. A
  /// payload with no readable origin is admitted; its age is not known, so
  /// [post] keeps it for one attempt only.
  Map<String, dynamic>? _admit(String raw) {
    try {
      final payload = jsonDecode(raw);
      if (payload is! Map<String, dynamic> ||
          payload['version'] != 1 ||
          payload['trail'] is! List ||
          payload['gauge'] is! List) {
        return null;
      }
      final origin = payload['origin'];
      if (origin is num &&
          _clock().millisecondsSinceEpoch - origin > keepFor.inMilliseconds) {
        return null;
      }
      return payload;
    } catch (_) {
      return null;
    }
  }

  /// The body within [bodyLimit], cut to the tail the recovery page shows
  /// when the whole payload is over it; null when even that is.
  String? _body(Map<String, dynamic>? payload) {
    if (payload == null) return null;
    var body = jsonEncode(payload);
    if (utf8.encode(body).length <= bodyLimit) return body;
    final trail = payload['trail'] as List, gauge = payload['gauge'] as List;
    body = jsonEncode({
      ...payload,
      'trail': trail.sublist(
        trail.length - (trail.length < 16 ? trail.length : 16),
      ),
      'gauge': gauge.sublist(
        gauge.length - (gauge.length < 8 ? gauge.length : 8),
      ),
    });
    return utf8.encode(body).length <= bodyLimit ? body : null;
  }
}

/// What the app retains, as counts the holders themselves report: each
/// writes its phrase when what it holds changes, and the page's gauge reads
/// them all once a second, so the recovery page can show what was held
/// before a kill.
class BootHeld {
  static final _phrases = <String, String>{};

  /// [holder] now holds what [phrase] says, or nothing when it is null.
  static void report(String holder, String? phrase) {
    if (phrase == null) {
      _phrases.remove(holder);
    } else {
      _phrases[holder] = phrase;
    }
  }

  /// The gauge segment, 'held catalog 6,431/6,449 · population 8,192x117',
  /// or null when nothing is held.
  static String? get gauge =>
      _phrases.isEmpty ? null : 'held ${_phrases.values.join(' · ')}';
}
