
import 'package:flutter/services.dart';
import 'package:flutter/painting.dart';
import '../platform/main_thread_decode.dart';

/// The team imagery copied into this repo with its provenance manifest.
/// Every path here is vouched for by `assets/teams/index.json`; an absent
/// team renders its code rather than a stock image.
class TeamMedia {
  const TeamMedia._(this.teams);
  final Map<String, Map<String, dynamic>> teams;
  static TeamMedia? cached;
  static Future<TeamMedia>? _loaded;
  static Future<TeamMedia> load() =>
      _loaded ??= rootBundle.loadString('assets/teams/index.json').then((text) {
        final j = decodeJson(text) as Map<String, dynamic>;
        if (j['object'] != 'QuantlayTeamMediaV1') {
          throw const FormatException('Unknown team media manifest.');
        }
        return cached = TeamMedia._({
          for (final e in (j['teams'] as Map<String, dynamic>).entries)
            e.key: e.value as Map<String, dynamic>,
        });
      });

  /// The probability strip reads the recorded team identity colors, rather
  /// than the separate card-material palette. Similar primaries use a recorded
  /// alternate for the home side; no new palette color is synthesized.
  (Color, Color)? probabilityColors(String away, String home) {
    List<Color> colors(String code) => [
      for (final raw
          in teams[code == 'LAR' ? 'LA' : code]?['colors'] ?? const [])
        if (raw is String && RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(raw))
          Color(0xff000000 | int.parse(raw.substring(1), radix: 16)),
    ];
    final a = colors(away), h = colors(home);
    if (a.isEmpty || h.isEmpty) return null;
    double gap(Color first, Color second) {
      final x = HSVColor.fromColor(first), y = HSVColor.fromColor(second);
      final raw = (x.hue - y.hue).abs();
      final hue = raw > 180 ? 360 - raw : raw;
      return hue / 180 +
          (x.saturation - y.saturation).abs() +
          (x.value - y.value).abs();
    }

    var homeColor = h.first;
    if (gap(a.first, homeColor) < .4) {
      homeColor =
          h.skip(1).where((color) => gap(a.first, color) >= .4).firstOrNull ??
          homeColor;
    }
    return (a.first, homeColor);
  }

  String? logo(String code, {required bool dark}) =>
      teams[code]?[dark ? 'logoDark' : 'logo']?['path'] as String?;
  String name(String code, String fallback) =>
      (teams[code]?['name'] as String?) ?? fallback;

  /// Admit only a sourced, season-bound pair. Never mirror a branded helmet.
  String? helmet(String code, {required int? season, required bool home}) {
    final raw = teams[code]?['helmets'];
    if (season == null || raw is! Map) return null;
    final entry = raw['$season'];
    if (entry is! Map || entry['verified'] != true) return null;
    final image = entry[home ? 'left' : 'right'];
    if (image is! Map ||
        image['source'] is! String ||
        image['sha256'] is! String) {
      return null;
    }
    final path = image['path'];
    return path is String &&
            path.startsWith('assets/teams/') &&
            !path.contains('..')
        ? path
        : null;
  }

  String nick(String code, String fallback) =>
      (teams[code]?['nick'] as String?) ?? fallback;
}
