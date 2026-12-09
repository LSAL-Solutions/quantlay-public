import '../explorer/explorer_bundle.dart';
import '../published_week/game_card_read.dart';
import 'package:flutter/foundation.dart';

import '../homepage/home_analysis.dart';
import 'passing_sample.dart';
import 'workspace_data.dart';

const runChannels = [
  'L-END',
  'L-TAC',
  'L-GUA',
  'MID',
  'R-GUA',
  'R-TAC',
  'R-END',
];
const runAbbreviations = ['LE', 'LT', 'LG', 'M', 'RG', 'RT', 'RE'];

enum AttackChapter { overview, run, pass, situations }

enum BriefTone { brief, skeptical, studio, filmRoom }

String chapterName(AttackChapter chapter) => switch (chapter) {
  AttackChapter.overview => 'Overview',
  AttackChapter.run => 'Run',
  AttackChapter.pass => 'Pass',
  AttackChapter.situations => 'Situations',
};
String toneName(BriefTone tone) => switch (tone) {
  BriefTone.brief => 'Brief',
  BriefTone.skeptical => 'Skeptical',
  BriefTone.studio => 'Studio',
  BriefTone.filmRoom => 'Film room',
};
String percent(double share) => '${(share * 100).toStringAsFixed(1)}%';
String yards(double value) =>
    '${value == value.roundToDouble() ? value.toStringAsFixed(0) : value.toStringAsFixed(1)} yd';

/// Immutable context captured at the click, including the exact forecast and
/// historical evidence revisions. Tone changes prose framing only.
@immutable
class AttackEvidence {
  AttackEvidence({
    required this.facts,
    required this.team,
    this.chapter = AttackChapter.overview,
    this.selection,
    this.tone = BriefTone.brief,
  }) {
    if (team != facts.home && team != facts.away) {
      throw const FormatException('Attack team is outside this saved game.');
    }
    if (selection != null &&
        !(chapter == AttackChapter.run && runChannels.contains(selection)) &&
        !(chapter == AttackChapter.pass &&
            [...passingDepths, 'unknown'].contains(selection))) {
      throw const FormatException('Unknown attack selection.');
    }
  }
  final WorkspaceFacts facts;
  final WorkspaceTeam team;
  final AttackChapter chapter;
  final String? selection;
  final BriefTone tone;
  WorkspaceTeam get opponent => team == facts.home ? facts.away : facts.home;
  String get snapshotKey => facts.bundle.snapshotKey;
  String get label =>
      '${team.code} · ${chapterName(chapter)}${selection == null ? '' : ' · ${chapter == AttackChapter.run ? laneName(selection!) : depthName(selection!)}'}';
  String get sourceDigest => chapter == AttackChapter.pass
      ? facts.passingSource['sha256'] as String? ?? facts.sourceDigest
      : facts.sourceDigest;
  String get resultId =>
      'attack:${facts.bundle.member.gameId}:${facts.bundle.member.digest}:${team.code}:${chapter.name}:${selection ?? 'all'}:$sourceDigest';
  AttackEvidence select(AttackChapter next, [String? id]) => AttackEvidence(
    facts: facts,
    team: team,
    chapter: next,
    selection: id,
    tone: tone,
  );
  AttackEvidence withTone(BriefTone value) => AttackEvidence(
    facts: facts,
    team: team,
    chapter: chapter,
    selection: selection,
    tone: value,
  );

  String get lead {
    final largest =
        team.rushing.lanes
            .where((v) => runChannels.contains(v.channel))
            .toList()
          ..sort((a, b) => b.count.compareTo(a.count));
    if (largest.isEmpty) {
      return 'No directional rushing comparison is published.';
    }
    final lane = largest.first;
    return '${laneName(lane.channel)} is ${team.name}’s largest published run lane: ${percent(team.rushing.share(lane))} of ${team.rushing.n} recorded rushes.';
  }

  String runFinding(String id) {
    final offense = team.rushing.lane(id), defense = team.opponent?.lane(id);
    if (offense == null) {
      return '${laneName(id)} has no published offense count; it is not assumed to be zero.';
    }
    return '${team.name}: ${percent(team.rushing.share(offense))} of carries (${offense.count}/${team.rushing.n}). '
        '${defense == null ? '${opponent.name} has no published comparison for this lane.' : '${opponent.name}: ${percent(team.opponent!.share(defense))} of rushes faced (${defense.count}/${team.opponent!.n}).'}';
  }

  String runGain(String id) {
    final a = team.rushing.lane(id)?.median,
        b = team.opponent?.lane(id)?.median;
    return '${team.name} median gain: ${a == null ? 'unpublished' : yards(a)}. '
        '${opponent.name} median allowed: ${b == null ? 'unpublished' : yards(b)}.';
  }

  String passFinding(String id) {
    final a = team.passing, b = team.opponentPassing;
    if (a == null) return 'Passing depth is unavailable for this saved cohort.';
    return '${team.name}: ${percent(a.share(id))} of targeted throws (${a.counts[id]}/${a.n}) ${id == 'unknown' ? 'have unknown depth' : 'travel ${depthRange(id)} in the air'}. '
        '${b == null ? 'No opponent comparison is connected.' : '${opponent.name}: ${percent(b.share(id))} of targets faced (${b.counts[id]}/${b.n}) in the same depth group.'}';
  }

  String get finding => switch (chapter) {
    AttackChapter.run =>
      '${runFinding(selection ?? 'MID')} ${runGain(selection ?? 'MID')}',
    AttackChapter.pass => passFinding(selection ?? 'short'),
    AttackChapter.overview => lead,
    AttackChapter.situations => 'Down, distance, pressure and availability are not connected as supported comparisons in this brief.',
  };
  String get framing => switch (tone) {
    BriefTone.brief => 'Start with the recorded shape of the attack.',
    BriefTone.skeptical =>
      'Read the sample before drawing the matchup conclusion.',
    BriefTone.studio => 'The picture starts with where the ball goes.',
    BriefTone.filmRoom =>
      'Separate direction, depth and gain before joining the story.',
  };
  String get runFraming => switch (tone) {
    BriefTone.brief =>
      'Compare the lanes ${team.name} used with the directions ${opponent.name} faced. The filled and outlined halves share one area scale.',
    BriefTone.skeptical => 'A frequently used lane is not automatically an advantage. Compare carry share first; then read gain in yards on its own scale.',
    BriefTone.studio =>
      'Start on the ground: where does ${team.name} send the ball? Put those carries beside the rushes ${opponent.name} has faced.',
    BriefTone.filmRoom => 'Read left to right from the offense’s perspective. Each paired sector compares one lane; usage and yards remain separate reads.',
  };
  String get passFraming => switch (tone) {
    BriefTone.brief => 'These are targeted throws grouped by recorded air yards. The flow describes destination depth, not a route, completion rate or all quarterback dropbacks.',
    BriefTone.skeptical => 'Depth tells us where a targeted throw went. It cannot establish a completion, a protection result or a route matchup by itself.',
    BriefTone.studio => 'Through the air, follow the wider ribbons. They hold more recorded targets; the labels keep the depth and the exact count visible.',
    BriefTone.filmRoom => 'Trace the ball to its air-yard group. Sacks, scrambles and throws without an identified receiver remain outside this target flow.',
  };
  String get caveat =>
      'These are 2025 observations, including postseason, carried into this saved matchup. Usage is not success, and the pairing does not establish an opponent effect or change the forecast.';
  String get sourceDetails =>
      '''Game: ${facts.bundle.member.gameId}
Forecast: ${GameCardRead(facts.bundle).digest}
Saved: ${facts.bundle.dateLabel} · ${facts.bundle.timeLabel}
Offense: ${team.name}; defense: ${opponent.name}
Window: ${facts.window}
Roster bridge: ${facts.rosterAsOf}
Run source: conditioned_exhibits_g1 (carried team observations); SHA-256 ${facts.sourceDigest}
Run denominator: all type_code 5 rushes; cells below 6 observations are unpublished. Unspecified and unpublished rushes remain in the denominator. Quantiles: p10, p25, p50, p75, p90.
Pass source: ${facts.passingSource['authority'] ?? 'not connected'}; revision ${facts.passingSource['revision'] ?? 'unavailable'}
Pass SHA-256: ${facts.passingSource['sha256'] ?? 'unavailable'}
Pass filter: ${facts.passingSource['filter'] ?? 'unavailable'}
Charts: paired area-scaled run sectors; count-conserving passing-depth flow. Gain and share have separate units.
Result: $resultId
Follow-ups: explain this attack; inspect saved paths; compare an existing outcome with a matching price.''';
  HomeAnalysis get analysis => HomeAnalysis(
    id: resultId,
    kind: AnalysisKind.tendency,
    bundle: facts.bundle,
    category: '2025 observed attack',
    title: '${team.name} · ${chapterName(chapter)}',
    excerpt: finding,
    source:
        '2025 full season · ${team.name} vs ${opponent.name} · historical observations',
    sourceDigest: sourceDigest,
    detail: sourceDetails,
    action: 'Explore ${team.name}’s attack',
    unit: 'share of observed cohort',
    data: const [],
  );
}
