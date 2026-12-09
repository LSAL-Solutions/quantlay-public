import '../explorer/explorer_bundle.dart';

String _required(Map j, String key) {
  final value = j[key];
  if (value is! String || value.trim().isEmpty) {
    throw FormatException('Missing forecast run $key.');
  }
  return value;
}

DateTime? _date(Map j, String key) =>
    j[key] == null ? null : DateTime.parse(_required(j, key)).toUtc();

enum ForecastUpdateStatus {
  included('In the forecast'),
  pending('Not yet'),
  unmodelled('Not modelled'),
  live('Live');

  const ForecastUpdateStatus(this.label);
  final String label;
}

/// An effect is supplied by a run receipt, never estimated from a headline.
class ForecastEffect {
  ForecastEffect.fromJson(Map j)
    : label = _required(j, 'label'),
      basisDigest = _required(j, 'basisDigest'),
      estimated = j['estimated'] == true,
      delta = (j['delta'] as num?)?.toDouble(),
      before = (j['before'] as num?)?.toDouble(),
      after = (j['after'] as num?)?.toDouble() {
    if ((delta == null && (before == null || after == null)) ||
        [delta, before, after].nonNulls.any((v) => !v.isFinite)) {
      throw const FormatException('An effect needs a finite measured value.');
    }
  }
  final String label, basisDigest;
  final bool estimated;
  final double? delta, before, after;
  bool matches(GameIdentity b) => basisDigest == b.member.digest;
  String get text => before != null && after != null
      ? '$label ${number(before!)} → ${number(after!)}'
      : '$label ${delta! > 0
            ? '+'
            : delta! < 0
            ? '−'
            : ''}${number(delta!.abs())}';
  static String number(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(1);
}

/// Optional model annotation. A receipt is still required for real inclusion.
class ReportModelContext {
  ReportModelContext.fromJson(Map j)
    : forecastDigest = _required(j, 'forecastDigest'),
      status = ForecastUpdateStatus.values.byName(_required(j, 'status')),
      reason = j['reason'] as String?,
      queuePosition = j['queuePosition'] as int?,
      clock = j['clock'] as String?,
      effect = j['effect'] is Map
          ? ForecastEffect.fromJson(j['effect'] as Map)
          : null {
    if ((queuePosition != null &&
            (queuePosition! < 1 || status != ForecastUpdateStatus.pending)) ||
        (status == ForecastUpdateStatus.unmodelled &&
            (reason == null || reason!.trim().isEmpty)) ||
        (status == ForecastUpdateStatus.pending &&
            effect != null &&
            !effect!.estimated)) {
      throw const FormatException('Incomplete report model relationship.');
    }
  }
  final String forecastDigest;
  final ForecastUpdateStatus status;
  final String? reason, clock;
  final int? queuePosition;
  final ForecastEffect? effect;
  bool matches(GameIdentity b) => forecastDigest == b.member.digest;
}

enum ForecastRunPhase { scheduled, running, completed, live }

/// Immutable metadata for a saved version. Reading it never overwrites a run.
class ForecastVersion {
  ForecastVersion.fromJson(Map j)
    : digest = _required(j, 'digest'),
      savedAt = DateTime.parse(_required(j, 'savedAt')).toUtc(),
      label = _required(j, 'label'),
      count = j['count'] as int,
      summary = j['summary'] as String? {
    if (count < 1) throw const FormatException('Invalid saved run count.');
  }
  final String digest, label;
  final DateTime savedAt;
  final int count;
  final String? summary;
}

enum ForecastTickKind { run, input }

class ForecastCadenceTick {
  ForecastCadenceTick.fromJson(Map j)
    : at = DateTime.parse(_required(j, 'at')).toUtc(),
      kind = ForecastTickKind.values.byName(_required(j, 'kind'));
  final DateTime at;
  final ForecastTickKind kind;
}

/// Published by the shared scheduler, scoped to the saved forecast on screen.
/// None of these times is inferred from a browser refresh or a kickoff time.
class ForecastRun {
  ForecastRun.fromJson(Map j)
    : id = _required(j, 'id'),
      gameId = _required(j, 'gameId'),
      season = j['season'] as int,
      forecastDigest = _required(j, 'forecastDigest'),
      updatedAt = DateTime.parse(_required(j, 'updatedAt')).toUtc(),
      phase = ForecastRunPhase.values.byName(_required(j, 'phase')),
      sample = j['sample'] == true,
      nextAt = _date(j, 'nextAt'),
      completedAt = _date(j, 'completedAt'),
      intervalSeconds = j['intervalSeconds'] as int?,
      completed = j['completed'] as int?,
      total = j['total'] as int?,
      change = j['change'] as String?,
      cadence = j['cadence'] as String?,
      ticks = List.unmodifiable([
        for (final t in j['ticks'] as List? ?? const [])
          ForecastCadenceTick.fromJson(t as Map),
      ]),
      versions = List.unmodifiable([
        for (final v in j['versions'] as List? ?? const [])
          ForecastVersion.fromJson(v as Map),
      ]) {
    if ((intervalSeconds != null && intervalSeconds! <= 0) ||
        (completed != null && completed! < 0) ||
        (total != null && total! < 1) ||
        (completed != null && total != null && completed! > total!) ||
        (phase == ForecastRunPhase.scheduled && nextAt == null) ||
        (phase == ForecastRunPhase.running &&
            (completed == null || total == null)) ||
        (phase == ForecastRunPhase.completed &&
            (completedAt == null || total == null)) ||
        (completedAt != null && completedAt!.isAfter(updatedAt)) ||
        versions.any((v) => v.savedAt.isAfter(updatedAt)) ||
        ticks.any((t) => t.at.isAfter(updatedAt)) ||
        versions.map((v) => v.digest).toSet().length != versions.length) {
      throw const FormatException('Invalid forecast run state.');
    }
  }
  final String id, gameId, forecastDigest;
  final int season;
  final ForecastRunPhase phase;
  final bool sample;
  final DateTime updatedAt;
  final DateTime? nextAt, completedAt;
  final int? intervalSeconds, completed, total;
  final String? change, cadence;
  final List<ForecastVersion> versions;
  final List<ForecastCadenceTick> ticks;
  bool matches(GameIdentity b) =>
      gameId == b.member.gameId &&
      season == b.season &&
      forecastDigest == b.member.digest;
  double remainingFraction(DateTime now) {
    if (nextAt == null || intervalSeconds == null) return 0;
    return (nextAt!.difference(now).inSeconds / intervalSeconds!).clamp(0, 1);
  }
}
