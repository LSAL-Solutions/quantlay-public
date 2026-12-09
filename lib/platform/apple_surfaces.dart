import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// The iOS app's surfaces outside the app (ios/Runner/AppleSurfaces.swift): a followed game on the Lock Screen and
/// in the Dynamic Island, and the week on the Home Screen. Every call sends JSON in the shapes the widgets read
/// (ios/Shared/QuantlayShared.swift), its colours as 0xAARRGGBB from the app's own theme and team fields, so the
/// widgets wear the site's tokens rather than colours of their own.
abstract final class AppleSurfaces {
  static const _channel = MethodChannel('quantlay/apple');

  /// The iOS app has them; the web and Android do not.
  static bool get available =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// Sends [json] to [method]; false where the surface could not take it (no iOS, Live Activities off, a game not
  /// followed).
  static Future<bool> call(String method, Map<String, Object?> json) async {
    if (!available) return false;
    try {
      return await _channel.invokeMethod<bool>(method, jsonEncode(json)) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  /// The games on the Lock Screen now, by id.
  static Future<List<String>> followed() async {
    if (!available) return const [];
    try {
      return await _channel.invokeListMethod<String>('followed') ?? const [];
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }

  /// A side as the widgets draw it: its code and name on its team field.
  static Map<String, Object> team(String code, {String? name}) {
    final field = QuantlayTeamFields.forCode(code);
    return {
      'code': code,
      'name': name ?? code,
      'field': field.field.toARGB32(),
      'ink': field.ink.toARGB32(),
    };
  }

  /// The app's theme in both appearances: the ground, the sheet, the inks, the accent and the rule.
  static Map<String, Object> palette() => {
    'light': _tones(QuantlayTheme.light),
    'dark': _tones(QuantlayTheme.dark),
  };

  static Map<String, int> _tones(ThemeData theme) {
    final s = theme.colorScheme;
    final surfaces = QuantlaySurfaces.fromScheme(s);
    final register = theme.extension<QuantlayRegisterTheme>()!;
    return {
      'ground': surfaces.ground.toARGB32(),
      'surface': surfaces.sheet.toARGB32(),
      'ink': s.onSurface.toARGB32(),
      'quiet': s.onSurfaceVariant.toARGB32(),
      'accent': register.accent.toARGB32(),
      'rule': register.rule.toARGB32(),
    };
  }
}
