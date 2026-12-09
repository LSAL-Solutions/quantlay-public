import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'boot_trail.dart';

/// Site-wide limit on what a phone parses on its main thread. One large
/// parse builds its whole object graph at once, several times the payload's
/// size, and a phone's page is killed, not slowed, when that lands on top of
/// what it already holds: every killed session in the production trails had
/// just parsed megabytes, or was holding them. So a payload past
/// [phoneLimit] is refused on a phone rather than parsed; its reader treats
/// the refusal as the read failing and shows its own unavailable state. What
/// the worker decodes stays with the worker. Desktops and tests parse as
/// before.
abstract final class MainThreadDecode {
  /// The most one main-thread parse may take on a phone.
  static const phoneLimit = 512 * 1024;

  /// A phone's browser, where the limit holds.
  static bool get limited =>
      kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.android);

  /// The most a download meant for a main-thread parse may bring here.
  static int budget(int otherwise) => limited ? phoneLimit : otherwise;

  /// Throws [MainThreadDecodeRefused] when [bytes] of [what] are past the
  /// phone's limit here.
  static void check(int bytes, String what) {
    if (!limited || bytes <= phoneLimit) return;
    bootTrail('$what: $bytes bytes, past the phone decode limit, not parsed');
    throw MainThreadDecodeRefused(what, bytes);
  }
}

/// A payload a phone will not parse on its main thread.
class MainThreadDecodeRefused extends FormatException {
  MainThreadDecodeRefused(String what, int bytes)
    : super('$what is too large to read on this device ($bytes bytes).');
}

/// [jsonDecode], held to the phone's main-thread limit ([MainThreadDecode]).
Object? decodeJson(String source, {String what = 'A payload'}) {
  MainThreadDecode.check(source.length, what);
  return jsonDecode(source);
}
