

import '../explorer/explorer_bundle.dart';

enum KickoffRoofStatus { unknown, open, closed }

/// The selected forecast and the weather reading have separate clocks. A newer
/// weather report must never be described as an input to the saved simulation.
class KickoffWeather {
  KickoffWeather(Map<String, dynamic> j)
    : gameId = j['gameId'] as String,
      forecastDigest = j['forecastDigest'] as String,
      stadium = j['stadium'] as String,
      source = j['source'] as String,
      roofStatus = switch (j['roofStatus']) {
        null || 'unknown' => KickoffRoofStatus.unknown,
        'open' => KickoffRoofStatus.open,
        'closed' => KickoffRoofStatus.closed,
        _ => throw const FormatException('Invalid kickoff roof status.'),
      },
      sourceUrl = Uri.parse(j['sourceUrl'] as String),
      issuedAt = DateTime.parse(j['issuedAt'] as String),
      validAt = DateTime.parse(j['validAt'] as String),
      kickoffAt = j['kickoffAt'] is String
          ? DateTime.parse(j['kickoffAt'] as String)
          : null,
      retrievedAt = j['retrievedAt'] is String
          ? DateTime.parse(j['retrievedAt'] as String)
          : null,
      payload = Map<String, dynamic>.unmodifiable(j['payload'] as Map) {
    const codes = {
      'clear',
      'partly-cloudy',
      'cloudy',
      'overcast',
      'fog',
      'drizzle',
      'rain',
      'heavy-rain',
      'thunderstorm',
      'snow',
      'sleet',
      'hail',
      'windy',
    };
    // A reading is bound to the saved forecast it was taken beside, or, for a
    // published game with no saved forecast, to the game itself: its venue
    // and its kickoff (an empty digest). Either way it is never an input.
    if (gameId.isEmpty ||
        (forecastDigest.isNotEmpty &&
            !RegExp(r'^[a-f0-9]{64}$').hasMatch(forecastDigest)) ||
        stadium.isEmpty ||
        source.isEmpty ||
        sourceUrl.scheme != 'https' ||
        sourceUrl.host.isEmpty ||
        payload['version'] != '3.1' ||
        payload['updatedAt'] != j['issuedAt'] ||
        !{'celsius', 'fahrenheit'}.contains(payload['units']?['temperature'])) {
      throw const FormatException('Incomplete weather provenance.');
    }
    final forecast = payload['forecast'];
    if (forecast is! List ||
        forecast.isEmpty ||
        forecast.length > 7 ||
        payload['current'] is! Map ||
        payload['location']?['name'] is! String ||
        payload['id'] is! String) {
      throw const FormatException('Invalid weather payload.');
    }
    for (final row in [payload['current'], ...forecast]) {
      if (!codes.contains(row['conditionCode']) ||
          row['tempMin'] is! num ||
          row['tempMax'] is! num ||
          !(row['tempMin'] as num).isFinite ||
          !(row['tempMax'] as num).isFinite ||
          row['tempMin'] > row['tempMax']) {
        throw const FormatException('Invalid weather range.');
      }
    }
    final temp = payload['current']['temperature'],
        time = payload['time']?['localTimeOfDay'];
    if (temp is! num ||
        !temp.isFinite ||
        time is! num ||
        !time.isFinite ||
        time < 0 ||
        time > 1) {
      throw const FormatException('Invalid weather scene.');
    }
  }
  final String gameId, forecastDigest, stadium, source;

  /// Optional, sourced status at kickoff; a retractable roof is not presumed open.
  final KickoffRoofStatus roofStatus;
  final Uri sourceUrl;
  final DateTime issuedAt, validAt;
  final DateTime? kickoffAt, retrievedAt;

  bool covers(DateTime kickoff) =>
      (kickoffAt == null || kickoffAt!.isAtSameMomentAs(kickoff)) &&
      validAt.difference(kickoff).abs() <= const Duration(minutes: 30);
  final Map<String, dynamic> payload;
  bool matches(GameIdentity b, String venue) =>
      gameId == b.member.gameId &&
      forecastDigest == b.member.digest &&
      stadium == venue;
  bool newerThan(GameIdentity b) => issuedAt.isAfter(b.issueAt);
}
