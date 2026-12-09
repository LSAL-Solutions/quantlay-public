import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../demo/demo_panel.dart' show DemoAnchor;
import '../../layout/spacing.dart';
import '../../theme.dart';
import '../state/words_text.dart' show sentenceCase;
import '../../widgets/common.dart';
import '../live/game_result.dart';
import '../live/live_counts.dart';
import '../live/live_feed.dart';
import '../live/live_game.dart';
import '../live/live_summary_repository.dart';
import '../picks/live_picks.dart';
import '../picks/picks.dart';
import 'game_reading.dart';
import 'game_tabs.dart';
import 'reading_marks.dart';
import 'reading_model.dart';
import 'reading_sections.dart';
import 'settled.dart';

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// A team's line from its own side: "NO −9.5", "ATL +3", "NO PK".
String _line(String? team, double? line) {
  if (team == null || line == null) return '—';
  if (line == 0) return '$team PK';
  return '$team ${line < 0 ? '−' : '+'}${_fmt(line.abs())}';
}

/// Seconds of game time gone at a period and clock: the chart's x axis.
/// Regulation quarters run 15 minutes, a regular-season overtime 10.
int _elapsed(int period, int? clock) {
  if (period <= 0) return 0;
  if (period <= 4) return (period - 1) * 900 + (900 - (clock ?? 0));
  return 3600 + (period - 5) * 600 + (600 - (clock ?? 0));
}

/// The game page's Live tab (owner 2026-09-30, the Live game canvas): while
/// the game is in play the Overview becomes this. The state the sims rerun
/// from, who wins now with the count's history, the sims' lines now beside
/// before kickoff, the reader's picks in this game counted live, what the
/// last rerun moved and the Desk's latest quarter report. Every number is a
/// count in 100 live sims from the summary the feed names; until the first
/// is published the tab says so above tonight's pregame overview.
class LiveTab extends StatelessWidget {
  const LiveTab({
    super.key,
    required this.reading,
    required this.wide,
    required this.result,
    required this.onOpenProp,
    required this.onShow,
    this.scoreAbove = false,
  });
  final GameReading reading;
  final bool wide;
  final GameResult result;
  final ValueChanged<String> onOpenProp;
  final ValueChanged<GameTab> onShow;

  /// The page's header above shows the score and who has the ball, so the
  /// state card leaves them to it.
  final bool scoreAbove;

  @override
  Widget build(BuildContext context) {
    final feed = QuantlayLiveScope.maybeOf(context);
    final entry = feed?.liveFor(reading.gameId);
    final repo = feed?.liveSummaries;
    if (feed == null ||
        entry == null ||
        repo == null ||
        (reading.isMarginal && entry.sourceKind != 'tensorlens_marginal')) {
      return _waiting(context, null);
    }
    return ListenableBuilder(
      listenable: repo,
      builder: (context, _) {
        repo
          ..place(entry)
          ..want(entry);
        if (!reading.isMarginal) repo.wantReports(entry);
        final summary = repo.summaryOf(reading.gameId);
        // A previous summary may be held while the selected one downloads.
        // A new-model reading cannot borrow an archived simulation here.
        if (summary == null || (reading.isMarginal && !summary.isMarginal)) {
          if (repo.summaryFailed(entry)) return _waiting(context, entry);
          // Nothing in its place while it comes, for now (owner 2026-10-15:
          // "remove this for now"): the box score above carries the game.
          return const SizedBox.shrink();
        }
        return _LiveBody(
          reading: reading,
          summary: summary,
          entry: entry,
          repository: repo,
          wide: wide,
          now: feed.clock(),
          onShow: onShow,
          scoreAbove: scoreAbove,
        );
      },
    );
  }

  /// No live rerun to read yet: the score from the feed, and tonight's
  /// pregame overview beneath, as the notice says.
  Widget _waiting(BuildContext context, LiveGameState? entry) => QColumn(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    gap: QSpace.section,
    children: [
      LiveNotice(reading: reading, result: result),
      OverviewTab(
        reading: reading,
        wide: wide,
        onOpenProp: onOpenProp,
        onShow: onShow,
      ),
    ],
  );
}

class _LiveBody extends StatelessWidget {
  const _LiveBody({
    required this.reading,
    required this.summary,
    required this.entry,
    required this.repository,
    required this.wide,
    required this.now,
    required this.onShow,
    required this.scoreAbove,
  });
  final GameReading reading;
  final LiveSummary summary;
  final LiveGameState entry;
  final LiveSummaryRepository repository;
  final bool wide, scoreAbove;
  final DateTime now;
  final ValueChanged<GameTab> onShow;

  @override
  Widget build(BuildContext context) {
    // The demo's live step lights the state the sims rerun from.
    final state = DemoAnchor(
      id: 'live-state',
      child: LiveStateCard(
      reading: reading,
      summary: summary,
      now: now,
      score: !scoreAbove,
    ),
    );
    final who = _WhoWinsNow(reading: reading, summary: summary, wide: wide);
    final lines = _LinesNow(
      reading: reading,
      summary: summary,
      onProps: () => onShow(GameTab.props),
    );
    final picks = _PicksInThisGame(
      reading: reading,
      summary: summary,
      repository: repository,
    );
    final since = _SinceLast.orNull(summary);
    final report = _ReportCard(
      reading: reading,
      entry: entry,
      repository: repository,
      onShow: onShow,
    );
    if (!wide) {
      return QColumn(
        key: const ValueKey('live-tab'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.roomy,
        children: [state, who, lines, picks, ?since, report],
      );
    }
    Widget column(List<Widget> children) => Expanded(
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.roomy,
        children: children,
      ),
    );
    return Row(
      key: const ValueKey('live-tab'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: context.qlSpacing.horizontal(QSpace.roomy),
      children: [
        column([state, ?since]),
        column([who, lines]),
        column([picks, report]),
      ],
    );
  }
}

/// The state the sims rerun from: the period and clock, the score, who has
/// the ball and where, the last play, and which engine reran it on how many
/// paths, provisional until its replay check passes.
class LiveStateCard extends StatelessWidget {
  const LiveStateCard({
    super.key,
    required this.reading,
    required this.summary,
    required this.now,
    this.score = true,
  });
  final GameReading reading;
  final LiveSummary summary;
  final DateTime now;

  /// The score row, with the ball beside its side; left out where the
  /// page's header above carries both.
  final bool score;

  @override
  Widget build(BuildContext context) {
    final r = reading, s = summary.state, type = context.qlType;
    final ink = QuantlayReadingColors.of(context);
    final scheme = context.qlScheme;
    final ball = possessionTeam(s.possession, home: r.home, away: r.away);
    final clock = livePeriodWords(
      phase: s.phase,
      period: s.period,
      clockSeconds: s.clockSeconds,
    );
    final live = summary.engine.provisional ? 'Live (provisional)' : 'Live';
    final down = ball == null
        ? null
        : downWords(
            down: s.down,
            toGo: s.toGo,
            yardline100: s.yardline100,
            offense: ball,
            defense: ball == r.home ? r.away : r.home,
          );
    Widget side(String code, int? score, {required bool end}) => QColumn(
      crossAxisAlignment: end
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      gap: QSpace.hair,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            Flexible(
              child: Text(
                teamName(r, code),
                style: type.body.copyWith(color: scheme.onSurfaceVariant),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (ball == code)
              Semantics(
                label: 'has the ball',
                child: Icon(
                  Icons.sports_football,
                  size: 16,
                  color: scheme.onSurface,
                ),
              ),
          ],
        ),
        Text(score == null ? '—' : '$score', style: type.dataLarge),
      ],
    );
    return ReadingCard(
      child: QColumn(
        key: const ValueKey('live-state'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          Row(
            spacing: context.qlSpacing.horizontal(QSpace.tight),
            children: [
              LivePip(color: ink.over),
              Expanded(
                child: Text(
                  '$live · $clock',
                  style: type.kicker,
                ),
              ),
            ],
          ),
          if (score)
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: side(r.away, s.away, end: false)),
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text('score', style: type.caption),
                ),
                Expanded(child: side(r.home, s.home, end: true)),
              ],
            ),
          if (ball != null)
            ReadingCard(
              role: QSurfaceRole.well,
              child: Row(
                spacing: 12,
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '${teamName(r, ball)} ball',
                            style: type.label,
                          ),
                          if (down != null) TextSpan(text: ' · $down'),
                        ],
                      ),
                      style: type.body,
                    ),
                  ),
                  if (s.drive?.number case final n?)
                    Text('drive $n', style: type.data),
                ],
              ),
            ),
          if (s.lastPlay case final play?)
            Text(
              'Last play: ${play.endsWith('.') ? play : '$play.'}',
              style: type.body.copyWith(color: scheme.onSurfaceVariant),
            ),
          Text(_rerunNote(), style: type.caption),
        ],
      ),
    );
  }

  /// Which engine reran the state, on how many paths, how long ago.
  String _rerunNote() {
    final e = summary.engine;
    final paths = e.paths == null ? 'the' : _grouped(e.paths!);
    final at = summary.updatedAt;
    final ago = at == null
        ? null
        : now.difference(at).inSeconds < 60
        ? 'under a minute ago'
        : now.difference(at).inMinutes < 60
        ? '${now.difference(at).inMinutes} min ago'
        : 'at ${liveClockWords(at.toLocal().hour * 60 + at.toLocal().minute)}';
    if (summary.isMarginal) {
      return 'Updated from the observed game state${ago == null ? '.' : ' $ago.'}'
          '${e.provisional ? ' Provisional.' : ''}';
    }
    final note = e.name == 'quarter_filter'
        ? 'Matched at the last quarter break: the $paths sims from before '
              'kickoff whose score after the quarter matches this one. Reruns '
              'from this spot take over once they are published.'
        : 'Reruns from this spot after every change of possession and every '
              'score${ago == null ? '' : ': the last one $ago,'} on $paths sims; '
              '8,192 at each quarter break.';
    return e.provisional
        ? '$note Provisional until the live sims pass their replay check.'
        : note;
  }
}

String _grouped(int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

/// Who wins now: the words and the count, before kickoff beside it, and the
/// home side's count after every rerun since.
class _WhoWinsNow extends StatelessWidget {
  const _WhoWinsNow({
    required this.reading,
    required this.summary,
    required this.wide,
  });
  final GameReading reading;
  final LiveSummary summary;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final r = reading, s = summary, type = context.qlType;
    final ink = QuantlayReadingColors.of(context);
    final known = s.winHome != null && s.winAway != null;
    final homeLeads = !known || s.winHome! >= s.winAway!;
    final lead = homeLeads ? r.home : r.away;
    final other = homeLeads ? r.away : r.home;
    final p = known ? math.max(s.winHome!, s.winAway!) : null;
    final name = teamName(r, lead);
    int? before(String code) => code == r.home
        ? s.pregame?.winHome ?? r.game.win[r.home]
        : s.pregame?.winAway ?? r.game.win[r.away];
    // The way the count has gone since kickoff, as the treatment words it
    // ("Saints, pulling away"): ten or more up and clear, or ten or more
    // down and still ahead.
    final moved = p == null ? 0 : p - (before(lead) ?? p);
    final words = p == null ? '—' : s.winHome == s.winAway || p < 53
        ? 'A coin flip'
        : p >= 60 && moved >= 10
        ? '$name, pulling away'
        : moved <= -10
        ? '$name, holding on'
        : p < 60
        ? '$name, barely'
        : p < 70
        ? '$name, likely'
        : '$name, clearly';
    final otherNow = homeLeads ? s.winAway : s.winHome;
    return ReadingCard(
      child: QColumn(
        key: const ValueKey('live-who-wins'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          Text('Who wins now', style: type.kicker),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            spacing: 12,
            children: [
              Expanded(child: Text(words, style: type.headline)),
              OutOfHundred(p, style: type.dataLarge, color: ink.over),
            ],
          ),
          Text(
            [
              if (before(lead) case final b?) 'Before kickoff: $name $b/100.',
              '${teamName(r, other)} now ${otherNow ?? '—'}/100'
                  '${before(other) == null ? '.' : ' (were ${before(other)}).'}',
            ].join(' '),
            style: type.body.copyWith(color: context.qlScheme.onSurfaceVariant),
          ),
          _HistoryChart(reading: r, summary: s, height: wide ? 150 : 132),
          Text(
            s.isMarginal ? 'One point per published update.'
                : 'One point per rerun: every change of possession and every score.',
            style: type.caption,
          ),
        ],
      ),
    );
  }
}

/// The home side's win count after each published rerun, from its count
/// before kickoff (the dashed rule) to now, across the four quarters.
class _HistoryChart extends StatelessWidget {
  const _HistoryChart({
    required this.reading,
    required this.summary,
    required this.height,
  });
  final GameReading reading;
  final LiveSummary summary;
  final double height;

  @override
  Widget build(BuildContext context) {
    final r = reading, s = summary, type = context.qlType;
    final ink = QuantlayReadingColors.of(context);
    final rule = QuantlayRegisterTheme.of(context).rule;
    final before = s.pregame?.winHome ?? r.game.win[r.home] ?? s.winHome;
    final points = <(int, int)>[
      for (final h in s.history) (_elapsed(h.period, h.clockSeconds), h.home),
    ];
    if (before != null && (points.isEmpty || points.first.$1 > 0)) points.insert(0, (0, before));
    final nowX = _elapsed(s.state.period ?? 0, s.state.clockSeconds);
    if (s.winHome != null && (points.isEmpty || points.last.$1 < nowX || points.last.$2 != s.winHome)) {
      points.add((math.max(nowX, points.lastOrNull?.$1 ?? 0), s.winHome!));
    }
    final end = math.max(3600, points.lastOrNull?.$1 ?? nowX);
    final quarters = end > 3600 ? 5 : 4;
    final home = teamName(r, r.home);
    return Semantics(
      label:
          '$home win count after each rerun, from ${before ?? '—'} before kickoff to '
          '${s.winHome ?? '—'} now',
      excludeSemantics: true,
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.hair,
        children: [
          Text('$home · ${before ?? '—'} before kickoff', style: type.caption),
          SizedBox(
            height: height,
            child: RepaintBoundary(
              child: CustomPaint(
                size: Size.infinite,
                painter: _HistoryPainter(
                  points: points,
                  end: end.toDouble(),
                  before: before,
                  line: ink.over,
                  rule: rule,
                  dashed: ink.close,
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (var q = 1; q <= quarters; q++)
                Expanded(
                  flex: q <= 4 ? 900 : end - 3600,
                  child: Text(
                    q <= 4 ? 'Q$q' : 'OT',
                    textAlign: TextAlign.center,
                    style: type.caption,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HistoryPainter extends CustomPainter {
  _HistoryPainter({
    required this.points,
    required this.end,
    required this.before,
    required this.line,
    required this.rule,
    required this.dashed,
  });
  final List<(int, int)> points;
  final double end;
  final int? before;
  final Color line, rule, dashed;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 6.0;
    final w = size.width, h = size.height - pad * 2;
    double x(num t) => w * t / end;
    double y(num v) => pad + h * (1 - v / 100);
    final thin = Paint()
      ..color = rule
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, size.height - .5),
      Offset(w, size.height - .5),
      thin,
    );
    for (var q = 900; q < end; q += 900) {
      canvas.drawLine(Offset(x(q), 0), Offset(x(q), size.height), thin);
    }
    // Before kickoff: a dashed rule at the count, 4 on and 4 off.
    final dash = Paint()
      ..color = dashed
      ..strokeWidth = 1;
    for (var at = 0.0; before != null && at < w; at += 8) {
      canvas.drawLine(
        Offset(at, y(before!)),
        Offset(math.min(at + 4, w), y(before!)),
        dash,
      );
    }
    final path = Path();
    for (final (i, (t, v)) in points.indexed) {
      if (i == 0) {
        path.moveTo(x(t), y(v));
      } else {
        path.lineTo(x(t), y(v));
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    if (points.isEmpty) return;
    final last = points.last;
    canvas.drawCircle(
      Offset(x(last.$1), y(last.$2)),
      4.5,
      Paint()..color = line,
    );
  }

  @override
  bool shouldRepaint(_HistoryPainter old) =>
      old.points.length != points.length ||
      old.points.lastOrNull != points.lastOrNull ||
      old.end != end ||
      old.before != before ||
      old.line != line ||
      old.rule != rule;
}

/// The sims' lines now (the middle of the reruns from here) beside before
/// kickoff (the published reading's board and its sims' points). The books'
/// live lines are not read.
class _LinesNow extends StatelessWidget {
  const _LinesNow({
    required this.reading,
    required this.summary,
    required this.onProps,
  });
  final GameReading reading;
  final LiveSummary summary;

  /// Opens the Props tab, where every player line is rerun too.
  final VoidCallback onProps;

  @override
  Widget build(BuildContext context) {
    final r = reading, s = summary, type = context.qlType;
    final now = s.lines;
    final board = r.game.board;
    final preSpreadTeam = s.pregame?.spreadTeam ?? board?.favourite;
    final preSpread = s.pregame?.spreadLine ?? board?.spread;
    final preTotal = s.pregame?.total ?? board?.total;
    String n(double? v) => v == null ? '—' : _fmt(v);
    final rows = [
      (
        'Spread',
        _line(now?.spreadTeam, now?.spreadLine),
        _line(preSpreadTeam, preSpread),
      ),
      ('Total', n(now?.total), n(preTotal)),
      (
        '${teamName(r, r.home)} points',
        n(now?.homePoints),
        n(r.game.scoreMiddle[r.home]),
      ),
      (
        '${teamName(r, r.away)} points',
        n(now?.awayPoints),
        n(r.game.scoreMiddle[r.away]),
      ),
    ];
    TableRow row(String a, String b, String c, {bool head = false}) => TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(a, style: head ? type.caption : type.body),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            b,
            textAlign: TextAlign.end,
            style: head ? type.caption : type.dataStrong,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            c,
            textAlign: TextAlign.end,
            style: head
                ? type.caption
                : type.data.copyWith(color: context.qlScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
    return ReadingCard(
      child: QColumn(
        key: const ValueKey('live-lines'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          Text(s.isMarginal ? 'Lines now' : 'Lines, re-simulated', style: type.kicker),
          Table(
            columnWidths: const {0: FlexColumnWidth(1.4)},
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              row('Line', s.isMarginal ? 'Now' : 'Sims now', 'Before kickoff', head: true),
              for (final (a, b, c) in rows) row(a, b, c),
            ],
          ),
          Text(
            s.isMarginal ? 'Current medians beside the saved pregame reading.'
                : 'A sims’ line is the middle of the reruns from here. Books’ live '
                    'lines are not read.',
            style: type.caption,
          ),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: ActionLink(
              s.isMarginal ? 'Every prop' : 'Every prop, re-simulated',
              key: const ValueKey('live-props-link'),
              onTap: onProps,
            ),
          ),
        ],
      ),
    );
  }
}

/// The reader's picks in this game, each counted live against its count at
/// the pick, and the ticket they make on the same sims; the saved picks
/// hold the ticket and the hold-or-cash-out check.
class _PicksInThisGame extends StatelessWidget {
  const _PicksInThisGame({
    required this.reading,
    required this.summary,
    required this.repository,
  });
  final GameReading reading;
  final LiveSummary summary;
  final LiveSummaryRepository repository;

  @override
  Widget build(BuildContext context) {
    final picks = PicksScope.maybeOf(context);
    if (picks == null) return const SizedBox.shrink();
    final open = PicksLauncher.maybeOf(context);
    final type = context.qlType;
    final mine = [
      for (final p in picks.all)
        if (p.gameId == reading.gameId) p,
    ];
    final ticket = mine.isEmpty
        ? null
        : liveTicket(picks: mine, summary: summary, repository: repository);
    String name(String code) => teamName(reading, code);
    return ReadingCard(
      child: QColumn(
        key: const ValueKey('live-picks'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.base,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Your picks in this game', style: type.kicker),
              ),
              if (open != null && mine.isNotEmpty)
                TextButton(onPressed: open, child: const Text('All picks')),
            ],
          ),
          if (ticket == null)
            Text(
              'Pick a side on a prop or a game line and it is followed here, '
              'live, against the count you picked it at.',
              style: type.caption,
            )
          else ...[
            for (final leg in ticket.legs)
              LivePickRow(
                leg: leg,
                soFar: legSoFarWords(leg.pick, summary, name: name),
              ),
            // A phone opens the saved picks, where the ticket and the
            // hold-or-cash-out check are; a desktop, which has no such
            // sheet, carries them here.
            if (open != null)
              ReadingCard(
                role: QSurfaceRole.well,
                child: InkWell(
                  key: const ValueKey('live-ticket-check'),
                  onTap: open,
                  borderRadius: BorderRadius.circular(context.qlShapes.sm),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: Text(
                            ticket.legs.length > 1 ? _ticketWords(ticket) : 'Hold or cash out? The check is with your picks.',
                            style: type.body,
                          ),
                        ),
                        Text(
                          'Check',
                          style: type.label.copyWith(
                            color: context.qlScheme.primary,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right,
                          size: 20,
                          color: context.qlScheme.primary,
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else ...[
              if (ticket.legs.length > 1) LiveTicketCard(ticket: ticket),
              HoldOrCashOut(ticket: ticket),
            ],
          ],
        ],
      ),
    );
  }
}

/// "Your 3-leg ticket wins in 12/100 live sims (was 16)".
String _ticketWords(LiveTicket t) =>
    t.isMarginal ? 'Your ${t.legs.length}-leg ticket: ${t.now == null ? '—' : '${t.now}/100'}'
    : 'Your ${t.legs.length}-leg ticket wins in '
    '${t.now == null ? '—' : '${t.now}/100'} live sims'
    '${t.atPick == null ? '' : ' (was ${t.atPick})'}';

/// What the last rerun moved, from and to.
class _SinceLast extends StatelessWidget {
  const _SinceLast({required this.summary});
  final LiveSummary summary;

  static _SinceLast? orNull(LiveSummary s) =>
      (s.since?.changes.isEmpty ?? true) ? null : _SinceLast(summary: s);

  @override
  Widget build(BuildContext context) {
    final since = summary.since!, type = context.qlType;
    final ink = QuantlayReadingColors.of(context);
    final kicker = switch (since.event) {
      'possession' => 'Since the last possession',
      'score' => 'Since the last score',
      'quarter' || 'halftime' => 'Since the quarter break',
      _ => 'Since the last rerun',
    };
    String v(num x) => x is int ? '$x' : _fmt(x.toDouble());
    return ReadingCard(
      child: QColumn(
        key: const ValueKey('live-since'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.tight,
        children: [
          Text(kicker, style: type.kicker),
          for (final c in since.changes)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                Expanded(child: Text(c.label, style: type.body)),
                Text(
                  '${v(c.from)} → ${v(c.to)}',
                  // A count (whole, in 100) wears the direction it moved;
                  // a line moves neither way for the reader.
                  style: type.data.copyWith(
                    color: c.from is! int || c.to is! int
                        ? ink.close
                        : c.to > c.from
                        ? ink.over
                        : c.to < c.from
                        ? ink.under
                        : ink.close,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// The Desk's latest quarter report, opening the Report tab on it; before
/// the first, when it comes.
class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.reading,
    required this.entry,
    required this.repository,
    required this.onShow,
  });
  final GameReading reading;
  final LiveGameState entry;
  final LiveSummaryRepository repository;
  final ValueChanged<GameTab> onShow;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    LiveQuarterReport? latest;
    for (final v
        in reading.isMarginal
            ? const <ReportVersion>[]
            : ReportVersion.live.reversed) {
      latest = repository.reportOf(reading.gameId, v);
      if (latest != null) break;
    }
    final next = ReportVersion.live
        .where(
          (v) =>
              repository.reportOf(reading.gameId, v) == null &&
              !v.reachedBy(phase: entry.phase, period: entry.period),
        )
        .firstOrNull;
    return ReadingCard(
      child: InkWell(
        key: const ValueKey('live-report'),
        onTap: () => onShow(GameTab.read),
        borderRadius: BorderRadius.circular(context.qlShapes.sm),
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.tight,
          children: [
            Text(
              latest == null
                  ? 'Report'
                  : 'Report · ${sentenceCase(latest.version.asOfWords)}',
              style: type.kicker,
            ),
            Text(
              latest?.headline ??
                  'The Desk writes this game up at the end of each quarter.',
              style: latest == null ? type.body : type.headline,
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    [
                      if (next != null) 'Next ${next.when}',
                      latest == null
                          ? 'The pregame report is on the Report tab'
                          : 'Read the report',
                    ].join(' · '),
                    style: type.caption,
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: context.qlScheme.onSurfaceVariant,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
