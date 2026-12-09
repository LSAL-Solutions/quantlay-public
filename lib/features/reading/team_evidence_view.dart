import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import 'game_reading.dart';
import 'reading_charts.dart';
import 'reading_sections.dart';
import 'team_evidence.dart';

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

String _games(int n) => '$n ${n == 1 ? 'game' : 'games'}';

/// The Teams tab's topics (owner 2026-10-05: the two long columns "scroll
/// forever"; "make the info easier to view and look at without losing
/// it"): tonight's sims, then the coaches' evidence, one topic at a time,
/// every block of it still there.
enum TeamTopic {
  tonight('Tonight'),
  offense('Offense'),
  defense('Defense'),
  coach('Coach'),
  flags('Flags');

  const TeamTopic(this.label);
  final String label;
}

/// A team's coaches as the hypervolumes read them (owner 2026-09-29: "the
/// OC, DC and HC profile hypervolumes: fronts, coverages, pass routes, run
/// gaps, timeouts, 4th-down aggression"): how its play-caller calls the
/// offense, how its defense is called, its head coach's game management and
/// its flags, every figure beside the league's tick. A tendency is better
/// for neither side, so it wears the neutral ink; flags are worse for the
/// team that draws them. History, never mixed with the sims.
class TeamEvidenceView extends StatelessWidget {
  const TeamEvidenceView({
    super.key,
    required this.team,
    required this.reading,
  });
  final ReadingTeam team;
  final GameReading reading;

  /// [team]'s blocks on [topic], in reading order and keyed, so two sides
  /// laid beside each other line up block by block. A block the side has
  /// no data for is left out.
  static Map<String, Widget> parts(
    TeamTopic topic,
    ReadingTeam team,
    GameReading reading,
  ) {
    final e = team.evidence;
    return switch (topic) {
      TeamTopic.tonight => {'sims': TeamPanel(team: team, reading: reading)},
      TeamTopic.offense => e?.offense == null
          ? const {}
          : _offense(e!.offense!, teamName(reading, team.vs)),
      TeamTopic.defense =>
        e?.defense == null ? const {} : _defense(e!.defense!),
      TeamTopic.coach => e?.coach == null || !_Coach.reads(e!.coach!)
          ? const {}
          : {'coach': _Coach(coach: e.coach!)},
      TeamTopic.flags =>
        e?.flags == null ? const {} : {'flags': _Flags(flags: e!.flags!)},
    };
  }

  @override
  Widget build(BuildContext context) {
    if (team.evidence == null) return const SizedBox.shrink();
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.roomy,
      children: [
        for (final topic in TeamTopic.values.skip(1))
          ...parts(topic, team, reading).values,
      ],
    );
  }
}

/// Who calls a side and which games are read: "Todd Monken, the head coach,
/// calls the plays himself. This season: 3 games; his 2025 calls: 17 games
/// with the Ravens."
String _who(CallEvidence c, String side) {
  final who = c.headCoach
      ? '${c.caller}, the head coach, calls the $side himself.'
      : '${c.caller} calls the $side.';
  final last = c.last;
  final parts = [
    if (c.now case final now?) 'This season: ${_games(now.games)}',
    if (last != null)
      '${c.now == null ? 'His' : 'his'} ${last.season} calls: ${_games(last.games)} with the ${last.name}'
    else
      '${c.now == null ? 'No' : 'no'} earlier season of his calls since 2023',
  ];
  return '$who ${parts.join('; ')}.';
}

/// One call as a track against the league: this season's rate, with his
/// last season's beneath; his last season's alone when this season has too
/// few plays of the kind.
Widget? _callTrack(CallRow r, CallEvidence c) {
  final unit = r.unit == 's' ? 'seconds' : 'in 100';
  final season = c.last?.season;
  if (r.value case final v? when (r.league ?? 0) > 0) {
    return RateTrack(
      label: r.label,
      tonight: v,
      league: r.league!,
      unit: unit,
      neutral: true,
      when: 'this season',
      note: r.last == null || season == null
          ? null
          : '$season: ${_fmt(r.last!)}'
                '${r.lastLeague == null ? '' : ' (league ${_fmt(r.lastLeague!)})'}',
    );
  }
  if (r.last case final v? when (r.lastLeague ?? 0) > 0 && season != null) {
    return RateTrack(
      label: r.label,
      tonight: v,
      league: r.lastLeague!,
      unit: unit,
      neutral: true,
      when: 'in $season',
      note: 'His $season calls: too few of these plays this season.',
    );
  }
  return null;
}

String _since(int? season) =>
    season == null || season >= 2026 ? 'this season' : 'since $season';

/// Shares of one kind of call, in 100, each bar beside the league's tick.
class _Mix extends StatelessWidget {
  const _Mix({required this.rows, required this.of});
  final List<MixRow> rows;

  /// What the shares are of: plays, targets, dropbacks.
  final String of;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final most = rows.fold<int>(
      1,
      (a, r) => math.max(a, math.max(r.per100, r.league)),
    );
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [
        for (final r in rows)
          Semantics(
            container: true,
            label: '${r.label}: ${r.per100} in 100 $of, league ${r.league}',
            excludeSemantics: true,
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.hair,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(child: Text(r.label, style: type.label)),
                    Text('${r.per100}', style: type.dataStrong),
                    Text(' · league ${r.league}', style: type.caption),
                  ],
                ),
                _TickBar(value: r.per100 / most, tick: r.league / most),
              ],
            ),
          ),
      ],
    );
  }
}

/// A share's bar with the league's tick across it.
class _TickBar extends StatelessWidget {
  const _TickBar({required this.value, required this.tick});
  final double value, tick;
  @override
  Widget build(BuildContext context) {
    final ink = QuantlayReadingColors.of(context);
    final bars = QuantlayBarTokens.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final w = box.maxWidth;
        return SizedBox(
          height: bars.bar,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                right: 0,
                top: (bars.bar - bars.thin) / 2,
                height: bars.thin,
                child: ReadingBar(
                  value: value,
                  color: bars.sideBar(ink.dotRest),
                  height: bars.thin,
                  track: bars.track,
                ),
              ),
              Positioned(
                left: (tick.clamp(0.0, 1.0) * w - 1).clamp(
                  0.0,
                  math.max(0.0, w - 2),
                ),
                top: 0,
                bottom: 0,
                width: 2,
                child: ColoredBox(color: ink.line),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A block of a side's evidence under its own kicker.
class _Block extends StatelessWidget {
  const _Block({required this.kicker, required this.children});
  final String kicker;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ReadingCard(
    child: QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [Text(kicker, style: context.qlType.kicker), ...children],
    ),
  );
}

/// The offense: its play-caller's calls against the league, how far it
/// throws and where it runs (beside what tonight's defense allows there),
/// and his personnel and the routes he threw to, charted a season late.
Map<String, Widget> _offense(CallEvidence c, String opponent) {
  final rows = [for (final r in c.rows) ?_callTrack(r, c)];
  final depth = [
    for (final b in c.depth)
      if ((b.league ?? 0) > 0) b,
  ];
  return {
    'calls': ReadingSection(
      kicker: 'How they call it',
      note: _who(c, 'plays'),
      child: rows.isEmpty
          ? const SizedBox.shrink()
          : _Rows(
              caption:
                  'In 100 plays of each kind, seconds for the pace; the tick is the league’s.',
              rows: rows,
            ),
    ),
    if (depth.isNotEmpty)
      'throws': _Block(
        kicker: 'How far they throw',
        children: [
          for (final b in depth)
            RateTrack(
              label: b.depth,
              tonight: b.per100.toDouble(),
              league: b.league!.toDouble(),
              unit: 'in 100 throws',
              neutral: true,
              when: 'this season',
              note: [
                '${b.attempts} ${b.attempts == 1 ? 'throw' : 'throws'}',
                if (b.perAttempt case final y?) '${_fmt(y)} yards an attempt',
                if (b.other case final y?) 'the $opponent allow ${_fmt(y)}',
              ].join(' · '),
            ),
          _Caption(
            'Their throws this season by how far the ball travels. What the $opponent allow is yards an attempt at that depth, ${_since(c.depthSince)}.',
          ),
        ],
      ),
    if (c.lanes.isNotEmpty)
      'runs': _Block(
        kicker: 'Where they run',
        children: [
          LaneChart(
            lanes: [
              for (final l in c.lanes)
                (
                  lane: l.lane,
                  per100: l.per100,
                  above: l.perCarry,
                  below: l.other,
                ),
            ],
            semanticLabel: [
              for (final l in c.lanes)
                '${l.lane}: ${l.per100} of 100 carries'
                    '${l.perCarry == null ? '' : ', ${_fmt(l.perCarry!)} a carry'}'
                    '${l.other == null ? '' : ', the $opponent allow ${_fmt(l.other!)}'}',
            ].join('; '),
          ),
          _Caption(
            'Bars: their designed runs by lane this season. Above: their yards a carry, in the over’s ink where it beats what the $opponent allow. Below: what the $opponent allow, ${_since(c.lanesSince)}.',
          ),
        ],
      ),
    if (c.personnel.isNotEmpty || c.routes.isNotEmpty)
      'personnel': _Block(
        kicker: c.personnel.isNotEmpty
            ? 'Personnel, ${c.charted}'
            : 'Routes thrown to, ${c.charted}',
        children: [
          if (c.personnel.isNotEmpty) _Mix(rows: c.personnel, of: 'plays'),
          if (c.personnel.isNotEmpty && c.routes.isNotEmpty)
            _Kicker('Routes thrown to, ${c.charted}'),
          if (c.routes.isNotEmpty) _Mix(rows: c.routes, of: 'targets'),
          _Caption(
            'Personnel and routes are charted a season late, so they are his ${c.charted} calls.',
          ),
        ],
      ),
  };
}

/// A caption in a block.
class _Caption extends StatelessWidget {
  const _Caption(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      Text(text, style: context.qlType.caption);
}

/// A second kicker inside a block.
class _Kicker extends StatelessWidget {
  const _Kicker(this.text);
  final String text;
  @override
  Widget build(BuildContext context) =>
      Text(text, style: context.qlType.kicker);
}

/// A play-caller's calls as tracks, under the caption that says how to
/// read them.
class _Rows extends StatelessWidget {
  const _Rows({required this.caption, required this.rows});
  final String caption;
  final List<Widget> rows;
  @override
  Widget build(BuildContext context) => ReadingCard(
    child: QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [_Caption(caption), ...rows],
    ),
  );
}

/// The defense: its play-caller's blitzes and boxes against the league,
/// his coverage and packages (charted a season late), and where the runs
/// against it go this season beside the league's yards there.
Map<String, Widget> _defense(CallEvidence c) {
  final rows = [for (final r in c.rows) ?_callTrack(r, c)];
  final man = c.man;
  final charted = man?.season ?? c.last?.season;
  final coverage = man != null && (man.league ?? 0) > 0;
  return {
    'calls': ReadingSection(
      kicker: 'How they defend',
      note: _who(c, 'defense'),
      child: rows.isEmpty
          ? const SizedBox.shrink()
          : _Rows(
              caption: 'In 100 plays of each kind; the tick is the league’s.',
              rows: rows,
            ),
    ),
    if (coverage || c.packages.isNotEmpty)
      'coverage': _Block(
        kicker: coverage
            ? 'Coverage, ${man.season}'
            : 'Defensive backs on the field, $charted',
        children: [
          if (coverage) ...[
            RateTrack(
              label: 'Man coverage',
              tonight: man.per100.toDouble(),
              league: man.league!.toDouble(),
              unit: 'in 100 dropbacks',
              neutral: true,
              when: 'in ${man.season}',
            ),
            if (c.shells.isNotEmpty) _Mix(rows: c.shells, of: 'dropbacks'),
          ],
          if (coverage && c.packages.isNotEmpty)
            _Kicker('Defensive backs on the field, $charted'),
          if (c.packages.isNotEmpty) _Mix(rows: c.packages, of: 'snaps'),
          _Caption(
            'Coverage and packages are charted a season late, so they are his $charted calls.',
          ),
        ],
      ),
    if (c.lanes.isNotEmpty)
      'runAt': _Block(
        kicker: 'Where they get run at',
        children: [
          LaneChart(
            higherIsBetter: false,
            lanes: [
              for (final l in c.lanes)
                (
                  lane: l.lane,
                  per100: l.per100,
                  above: l.perCarry,
                  below: l.other,
                ),
            ],
            semanticLabel: [
              for (final l in c.lanes)
                '${l.lane}: ${l.per100} of 100 runs against them'
                    '${l.perCarry == null ? '' : ', ${_fmt(l.perCarry!)} a carry allowed'}'
                    '${l.other == null ? '' : ', league ${_fmt(l.other!)}'}',
            ].join('; '),
          ),
          const _Caption(
            'Bars: designed runs against them by lane this season. Above: the yards a carry they allow, in the over’s ink where it is half a yard under the league’s, the under’s where it is over. Below: the league’s.',
          ),
        ],
      ),
  };
}

/// The head coach's game management: 4th downs and tries against a
/// league-average coach in the same spots, long field goals against punts,
/// early second-half timeouts, the two-minute drill before the half and
/// running with a late lead.
class _Coach extends StatelessWidget {
  const _Coach({required this.coach});
  final CoachEvidence coach;

  /// Whether any of the coach's calls has a league to read against.
  static bool reads(CoachEvidence c) {
    final f = c.fourthDowns, k = c.longKicks, t = c.tries;
    final o = c.timeouts, w = c.twoMinute, l = c.lateLead;
    return (f != null && f.decisions > 0 && f.leagueWent > 0) ||
        (k != null && k.chances >= 5 && (k.league ?? 0) > 0) ||
        (t != null && t.tries > 0) ||
        (o != null && o.league > 0) ||
        (w != null && w.seconds != null && (w.league ?? 0) > 0) ||
        (l != null && l.runs != null && (l.league ?? 0) > 0);
  }

  @override
  Widget build(BuildContext context) {
    final c = coach, type = context.qlType;
    final windows = [
      if (c.last case final l?) '${l.season} with the ${l.name} (${_games(l.games)})',
      if (c.now case final n?) 'this season (${_games(n.games)})',
    ];
    final f = c.fourthDowns, k = c.longKicks, t = c.tries;
    final o = c.timeouts, w = c.twoMinute, l = c.lateLead;
    final tracks = <Widget>[
      if (f != null && f.decisions > 0 && f.leagueWent > 0)
        RateTrack(
          label: 'Went for it on fourth down',
          tonight: f.went.toDouble(),
          league: f.leagueWent,
          unit: 'times',
          neutral: true,
          when: 'in these games',
          note:
              'Of ${f.decisions} fourth downs (forced ones left out); a league-average coach in the same spots went for it about ${_fmt(f.leagueWent)} times.'
              '${f.went == 0 ? '' : ' Converted ${f.converted} of ${f.went}.'}',
        ),
      if (k != null && k.chances >= 5 && (k.league ?? 0) > 0)
        RateTrack(
          label: 'Field goal tries 25 to 45 yards out',
          tonight: (100 * k.kicked / k.chances).roundToDouble(),
          league: k.league!.toDouble(),
          unit: 'in 100 fourth downs kicked',
          neutral: true,
          when: 'in these games',
          note: 'Kicked ${k.kicked} of ${k.chances} there; the rest were punts.',
        ),
      if (t != null && t.tries > 0 && t.leagueTwoPoint >= .5)
        RateTrack(
          label: 'Went for two after a touchdown',
          tonight: t.twoPoint.toDouble(),
          league: t.leagueTwoPoint,
          unit: 'times',
          neutral: true,
          when: 'in these games',
          note:
              'Of ${t.tries} tries; a league-average coach at the same scores went for two about ${_fmt(t.leagueTwoPoint)} times.',
        )
      else if (t != null && t.tries > 0)
        Text(
          'Went for two ${t.twoPoint} ${t.twoPoint == 1 ? 'time' : 'times'} in ${t.tries} tries after touchdowns.',
          style: type.body,
        ),
      if (o != null && o.league > 0)
        RateTrack(
          label: 'Second-half timeouts before the last five minutes',
          tonight: o.perGame,
          league: o.league,
          unit: 'a game',
          neutral: true,
          when: 'a game',
        ),
      if (w != null && w.seconds != null && (w.league ?? 0) > 0)
        RateTrack(
          label: 'Seconds between snaps, two-minute drill before the half',
          tonight: w.seconds!,
          league: w.league!,
          unit: 'seconds',
          neutral: true,
          when: 'in these games',
        ),
      if (l != null && l.runs != null && (l.league ?? 0) > 0)
        RateTrack(
          label: 'Runs when up 1 to 8 in the last five minutes',
          tonight: l.runs!.toDouble(),
          league: l.league!.toDouble(),
          unit: 'in 100 snaps',
          neutral: true,
          when: 'in these games',
          note: '${l.snaps} snaps.',
        ),
    ];
    if (tracks.isEmpty) return const SizedBox.shrink();
    return ReadingSection(
      kicker: 'Game management',
      note:
          '${c.name}, the head coach'
          '${windows.isEmpty ? '.' : ': ${windows.join(' and ')}.'}',
      child: ReadingCard(
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.snug,
          children: [
            Text(
              'The tick is the league’s; for fourth downs and tries, a league-average coach in the same spots.',
              style: type.caption,
            ),
            ...tracks,
          ],
        ),
      ),
    );
  }
}

/// The team's flags a game over its last games, against the league's: a
/// flag is worse for the team that draws it.
class _Flags extends StatelessWidget {
  const _Flags({required this.flags});
  final TeamFlags flags;

  @override
  Widget build(BuildContext context) {
    final f = flags;
    final when = 'a game over their last ${f.games}';
    return ReadingSection(
      kicker: 'Flags',
      note:
          'Their last ${_games(f.games)}, since ${f.sinceSeason} week ${f.sinceWeek}: a game, beside the league.',
      child: ReadingCard(
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.snug,
          children: [
            for (final r in f.rows)
              if (r.league > 0)
                RateTrack(
                  label: r.label,
                  tonight: r.perGame,
                  league: r.league,
                  unit: 'a game',
                  higherIsBetter: false,
                  when: when,
                ),
            if (f.yardsLeague > 0)
              RateTrack(
                label: 'Penalty yards',
                tonight: f.yards,
                league: f.yardsLeague,
                unit: 'yards a game',
                higherIsBetter: false,
                when: when,
              ),
          ],
        ),
      ),
    );
  }
}
