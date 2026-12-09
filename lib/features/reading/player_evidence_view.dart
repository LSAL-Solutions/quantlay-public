import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import 'game_reading.dart';
import 'player_evidence.dart';
import 'reading_charts.dart';
import 'reading_sections.dart';
import 'throw_clock_view.dart';

String _one(double v) => v.toStringAsFixed(1);

/// How he plays, by the questions his position asks (the old player
/// sheet's evidence, owner 2026-09-29: "coverage splits for a receiver,
/// gaps for a running back"): a receiver against the coverage, a back by
/// lane, a passer clean or pressured, blitzed, off play action and by
/// depth, each beside what tonight's opponent does. His history, never
/// mixed with the sims.
class PlayerEvidenceView extends StatelessWidget {
  const PlayerEvidenceView({
    super.key,
    required this.evidence,
    required this.reading,
    required this.position,
  });
  final PlayerEvidence evidence;
  final GameReading reading;
  final String? position;

  @override
  Widget build(BuildContext context) {
    final e = evidence;
    final sections = switch ((position ?? '').toUpperCase()) {
      'QB' => [?_throws(e.passing), ?_clock(e.passing), ?_lanes(e.rushing)],
      'RB' || 'FB' => [?_lanes(e.rushing), ?_coverage(e.receiving)],
      _ => [?_coverage(e.receiving), ?_lanes(e.rushing)],
    };
    if (sections.isEmpty) return const SizedBox.shrink();
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.roomy,
      children: sections,
    );
  }

  Widget? _coverage(ReceivingEvidence? r) =>
      r == null ? null : _Coverage(evidence: r, reading: reading);
  Widget? _lanes(RushingEvidence? r) =>
      r == null ? null : _Lanes(evidence: r, reading: reading);
  Widget? _throws(PassingEvidence? p) =>
      p == null ? null : _Throws(evidence: p, reading: reading);
  Widget? _clock(PassingEvidence? p) => switch (p?.timing) {
    final t? => ThrowClockView(clock: t, reading: reading),
    null => null,
  };
}

/// A split as a row: its name, a bar for its rate against the other rows',
/// the rate and its sample. The row tonight's opponent leans to is marked.
class _SplitRow extends StatelessWidget {
  const _SplitRow({
    required this.label,
    required this.rate,
    required this.unit,
    required this.sample,
    required this.of,
    this.theirs = false,
  });
  final String label, unit, sample;
  final double? rate;

  /// The largest rate among the rows, for the bar's length.
  final double of;

  /// The split tonight's opponent plays most.
  final bool theirs;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, ink = QuantlayReadingColors.of(context);
    return Semantics(
      container: true,
      label:
          '$label: ${rate == null ? 'too few to say' : '${_one(rate!)} $unit'}, $sample'
          '${theirs ? ', what tonight’s opponent plays most' : ''}',
      excludeSemantics: true,
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.hair,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: label, style: type.label),
                      if (theirs)
                        TextSpan(
                          text: '  · their usual',
                          style: type.caption.copyWith(color: ink.over),
                        ),
                    ],
                  ),
                ),
              ),
              Text(
                rate == null ? '—' : _one(rate!),
                style: type.dataStrong,
              ),
              Text(' $unit', style: type.caption),
            ],
          ),
          ReadingBar(
            value: rate == null || of <= 0 ? 0 : rate! / of,
            // His share in his team's colour on its game's page.
            color: theirs
                ? QuantlayBarTokens.of(context).sideBar(ink.over)
                : ink.dotRest,
          ),
          Text(sample, style: type.caption),
        ],
      ),
    );
  }
}

/// A receiver against the coverage: his targets against man and zone, by
/// shell and by route, beside how tonight's opponent covered last season.
class _Coverage extends StatelessWidget {
  const _Coverage({required this.evidence, required this.reading});
  final ReceivingEvidence evidence;
  final GameReading reading;
  @override
  Widget build(BuildContext context) {
    final e = evidence, type = context.qlType;
    final opp = teamName(reading, e.opponent);
    String sample(TargetSplit s) =>
        '${s.targets} ${s.targets == 1 ? 'target' : 'targets'}, ${s.catches} caught';
    final best = [
      e.vsMan.perTarget ?? 0,
      e.vsZone.perTarget ?? 0,
      for (final s in e.shells) s.split.perTarget ?? 0,
    ].fold<double>(0, (a, b) => b > a ? b : a);
    final manly = (e.opponentMan ?? 50) >= 50;
    final theirShell = e.opponentShells.firstOrNull?.shell;
    final now = e.thisSeason;
    return ReadingSection(
      kicker: e.charted ? 'Against the coverage' : 'His targets',
      note: e.charted
          ? 'His ${e.season} targets by the coverage he saw. Coverage is charted a season late.'
          : 'Coverage is charted a season late, and he has no ${e.season} targets to chart.',
      child: ReadingCard(
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.snug,
          children: [
            if (e.charted) ...[
              _SplitRow(
                label: 'Against man',
                rate: e.vsMan.perTarget,
                unit: 'yards a target',
                sample: sample(e.vsMan),
                of: best,
                theirs: e.opponentMan != null && manly,
              ),
              _SplitRow(
                label: 'Against zone',
                rate: e.vsZone.perTarget,
                unit: 'yards a target',
                sample: sample(e.vsZone),
                of: best,
                theirs: e.opponentMan != null && !manly,
              ),
            ],
            if (e.opponentMan case final man?)
              Text(
                '$opp played man on $man of 100 dropbacks in ${e.season}'
                '${e.opponentShells.isEmpty ? '.' : ': ${[for (final s in e.opponentShells) '${s.shell} ${s.per100}'].join(', ')}.'}',
                style: type.body,
              ),
            if (e.charted && e.shells.isNotEmpty) ...[
              Text('By shell', style: type.kicker),
              for (final s in e.shells)
                _SplitRow(
                  label: s.shell,
                  rate: s.split.perTarget,
                  unit: 'yards a target',
                  sample: sample(s.split),
                  of: best,
                  theirs: s.shell == theirShell,
                ),
            ],
            if (e.charted && e.routes.isNotEmpty) ...[
              Text('His routes', style: type.kicker),
              for (final r in e.routes)
                Row(
                  children: [
                    Expanded(child: Text(r.route, style: type.body)),
                    Text(
                      '${r.split.targets} targets'
                      '${r.split.perTarget == null ? '' : ' · ${_one(r.split.perTarget!)} a target'}',
                      style: type.caption,
                    ),
                  ],
                ),
            ],
            if (now != null) ...[
              Text('This season', style: type.kicker),
              Text(
                '${now.split.targets} ${now.split.targets == 1 ? 'target' : 'targets'} in ${now.games} '
                '${now.games == 1 ? 'game' : 'games'}'
                '${now.share == null ? '' : ', ${now.share} of every 100 his team threw'}: '
                '${now.split.catches} caught for ${now.split.yards} yards'
                '${now.split.perTarget == null ? '' : ', ${_one(now.split.perTarget!)} a target'}.',
                style: type.body,
              ),
              Text(
                'Inside the 20: ${now.redZoneTargets} '
                '${now.redZoneTargets == 1 ? 'target' : 'targets'}, '
                '${now.redZoneTouchdowns} ${now.redZoneTouchdowns == 1 ? 'touchdown' : 'touchdowns'}.',
                style: type.body,
              ),
              if (now.weeks.isNotEmpty) _Weeks(weeks: now.weeks),
            ],
          ],
        ),
      ),
    );
  }
}

/// His targets week by week this season: a small bar a week, the count on
/// it.
class _Weeks extends StatelessWidget {
  const _Weeks({required this.weeks});
  final List<({int week, int targets})> weeks;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, ink = QuantlayReadingColors.of(context);
    final most = weeks.fold<int>(1, (a, w) => w.targets > a ? w.targets : a);
    return Semantics(
      label: [for (final w in weeks) 'week ${w.week}: ${w.targets} targets'].join(', '),
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        spacing: 8,
        children: [
          for (final w in weeks)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('${w.targets}', style: type.data),
                const SizedBox(height: 2),
                Container(
                  width: 22,
                  height: 4 + 32 * w.targets / most,
                  color: ink.overWash,
                  alignment: Alignment.topCenter,
                  child: Container(height: 2, color: ink.over),
                ),
                const SizedBox(height: 2),
                Text('W${w.week}', style: type.kicker),
              ],
            ),
        ],
      ),
    );
  }
}

/// A back by lane: his carries across the seven lanes, left end to right
/// end, and what tonight's defence allows in each; then against a stacked
/// and a light box.
class _Lanes extends StatelessWidget {
  const _Lanes({required this.evidence, required this.reading});
  final RushingEvidence evidence;
  final GameReading reading;

  @override
  Widget build(BuildContext context) {
    final e = evidence, type = context.qlType;
    final opp = teamName(reading, e.opponent);
    String box(String words, CarrySplit s) => s.carries == 0
        ? ''
        : '$words: ${s.perCarry == null ? '${s.carries} carries' : '${_one(s.perCarry!)} a carry (${s.carries})'}';
    final boxes = [
      box('Against 8 or more in the box', e.stacked),
      box('6 or fewer', e.light),
    ].where((t) => t.isNotEmpty).join(' · ');
    return ReadingSection(
      kicker: 'Where he runs',
      note:
          'His ${e.carries} carries by lane since ${e.since}; beneath each, what the $opp defense allows there '
          '${e.opponentSince == 2026 ? 'this season' : 'since ${e.opponentSince}'}.',
      child: ReadingCard(
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.snug,
          children: [
            LaneChart(
              lanes: [
                for (final l in e.lanes)
                  (
                    lane: l.lane,
                    per100: l.per100,
                    above: l.perCarry,
                    below: l.allowed,
                  ),
              ],
              semanticLabel: [
                for (final l in e.lanes)
                  '${l.lane}: ${l.per100} of 100 carries'
                      '${l.perCarry == null ? '' : ', ${_one(l.perCarry!)} a carry'}'
                      '${l.allowed == null ? '' : ', $opp allows ${_one(l.allowed!)}'}',
              ].join('; '),
            ),
            Text(
              'Bars: his carries by lane. Above: his yards a carry, in the over’s ink where it beats what $opp allows. Below: what $opp allows.',
              style: type.caption,
            ),
            if (boxes.isNotEmpty) Text(boxes, style: type.body),
          ],
        ),
      ),
    );
  }
}

/// A passer: clean or pressured, blitzed or not, off play action or not,
/// and by how far the ball travels; beside tonight's opponent's blitz rate.
class _Throws extends StatelessWidget {
  const _Throws({required this.evidence, required this.reading});
  final PassingEvidence evidence;
  final GameReading reading;
  @override
  Widget build(BuildContext context) {
    final e = evidence, type = context.qlType;
    final opp = teamName(reading, e.opponent);
    String sample(ThrowSplit s) => [
      '${s.attempts} attempts',
      if (s.completion != null) '${s.completion} of 100 complete',
      if (s.sacks > 0) '${s.sacks} ${s.sacks == 1 ? 'sack' : 'sacks'}',
    ].join(', ');
    final pairs = [
      ('Clean', e.clean, 'Under pressure', e.pressured),
      ('Not blitzed', e.notBlitzed, 'Blitzed', e.blitzed),
      ('Straight dropback', e.noPlayAction, 'Play action', e.playAction),
    ];
    final best = [
      for (final (_, a, _, b) in pairs) ...[a.perAttempt ?? 0, b.perAttempt ?? 0],
      for (final d in e.depth) d.split.perAttempt ?? 0,
    ].fold<double>(0, (x, y) => y > x ? y : x);
    final blitzy = (e.opponentBlitz ?? 0) >= 30;
    return ReadingSection(
      kicker: 'How he throws',
      note:
          'His dropbacks since ${e.since}; throws exclude sacks. Pressure is charted a season late; the blitz and play action include this season.',
      child: ReadingCard(
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.snug,
          children: [
            // A split with no dropbacks stays off the card.
            for (final (a, sa, b, sb) in pairs) ...[
              if (sa.dropbacks > 0)
                _SplitRow(
                  label: a,
                  rate: sa.perAttempt,
                  unit: 'yards an attempt',
                  sample: sample(sa),
                  of: best,
                  theirs:
                      a == 'Not blitzed' && e.opponentBlitz != null && !blitzy,
                ),
              if (sb.dropbacks > 0)
                _SplitRow(
                  label: b,
                  rate: sb.perAttempt,
                  unit: 'yards an attempt',
                  sample: sample(sb),
                  of: best,
                  theirs: b == 'Blitzed' && blitzy,
                ),
            ],
            if (e.opponentBlitz case final blitz?)
              Text(
                '$opp blitz on $blitz of 100 dropbacks '
                '${e.opponentSince == 2026 ? 'this season' : 'since ${e.opponentSince}'}.',
                style: type.body,
              ),
            if (e.depth.isNotEmpty) ...[
              Text('By how far it travels', style: type.kicker),
              for (final d in e.depth)
                if (d.split.dropbacks > 0)
                _SplitRow(
                  label: d.depth,
                  rate: d.split.perAttempt,
                  unit: 'yards an attempt',
                  sample: sample(d.split),
                  of: best,
                ),
            ],
          ],
        ),
      ),
    );
  }
}
