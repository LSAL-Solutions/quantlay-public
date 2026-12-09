import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../platform/local_preferences.dart';

/// How a visitor arrives for the guided demo (docs/demo/README.md, owner
/// 2026-10-05: "an app forwards to the Quantlay app … when it receives that
/// URL it needs a button on the landing that says Start demo"). The
/// forwarding app (the live résumé) opens
///
///     https://quantlay.world/?demo=tour&from=resume&return=<its page>
///
/// and the landing offers "Start demo". With `step=<id>` the tour starts on
/// that step at once. Nothing about the visit is stored beyond this tab.
@immutable
class DemoEntry {
  const DemoEntry({required this.script, this.from, this.returnTo, this.step});

  /// The script asked for; `tour` is the one there is.
  final String script;

  /// Who sent the visitor, as the end of the tour names it ("the résumé").
  final String? from;

  /// Where the end of the tour sends the visitor back to: only an address
  /// on an allowed origin ([returnOrigins]), never an open redirect.
  final Uri? returnTo;

  /// The step to start on at once, by its id.
  final String? step;

  static const scripts = {'tour'};

  /// The senders the site names, by their `from` value.
  static const senders = {'resume': 'the résumé'};

  /// The origins a visitor may be sent back to: the live résumé's, plus
  /// any the build names (`--dart-define=QUANTLAY_DEMO_RETURN_ORIGINS=
  /// https://a.example,https://b.example`).
  static final returnOrigins = <String>{
    'http://localhost:3000',
    for (final o in const String.fromEnvironment(
      'QUANTLAY_DEMO_RETURN_ORIGINS',
    ).split(','))
      if (o.trim().isNotEmpty) o.trim(),
  };

  /// This tab's arrival, kept so a reload keeps the demo.
  static const _arrival = 'quantlay.demo';

  /// The entry [query] names, or none: an unknown script is no demo, an
  /// unknown sender is no label and a return off the allowed origins is no
  /// return.
  static DemoEntry? parse(Map<String, String> query, {Set<String>? origins}) {
    final script = query['demo'];
    if (script == null || !scripts.contains(script)) return null;
    final back = Uri.tryParse(query['return'] ?? '');
    final allowed =
        back != null &&
        (back.scheme == 'https' || back.scheme == 'http') &&
        back.host.isNotEmpty &&
        (origins ?? returnOrigins).contains(back.origin);
    final step = query['step'];
    return DemoEntry(
      script: script,
      from: query['from'],
      returnTo: allowed ? back : null,
      step: step == null || step.isEmpty ? null : step,
    );
  }

  /// The entry this page was opened with: the address's own query (the
  /// contract's form), or the query inside its `#` route, else this tab's
  /// earlier arrival.
  static DemoEntry? read(Uri address) {
    final route = Uri.tryParse(address.fragment);
    final arrived = parse({
      ...?route?.queryParameters,
      ...address.queryParameters,
    });
    if (arrived != null) {
      writePreference(_arrival, jsonEncode(arrived.toJson()), session: true);
      return arrived;
    }
    final kept = readPreference(_arrival, session: true);
    if (kept == null) return null;
    try {
      final j = jsonDecode(kept) as Map<String, dynamic>;
      // A reload resumes where the tour was, not on the step it opened on.
      return parse({
        for (final MapEntry(:key, :value) in j.entries)
          if (value is String && key != 'step') key: value,
      });
    } catch (_) {
      return null;
    }
  }

  /// The sender in words, when the site knows it.
  String? get fromWords => senders[from];

  Map<String, String> toJson() => {
    'demo': script,
    'from': ?from,
    'return': ?returnTo?.toString(),
    'step': ?step,
  };
}
