import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../live/live_feed.dart';
import '../live/live_game.dart';
import '../loading/loading_surface.dart';
import '../week_analysis/week_analysis.dart';
import 'game_reading.dart';
import 'live_report_view.dart';
import 'player_avatar.dart';
import 'reading_sections.dart';
import 'research_report.dart' show ResearchReportRepository;
import 'research_article.dart' show ReportNumbers;
import 'research_report_view.dart';

/// One game's read: the Desk's section of the week's analysis for this game
/// (QuantlayWeekAnalysisV1), with the figures it rests on. Owner 2026-09-30:
/// "move this week page to a tab call it the read … a model/view to be
/// shared across teams". Every game reads through the same model and view.
@immutable
class GameRead {
  const GameRead({required this.section, required this.analysis});
  final WeekAnalysisSection section;
  final WeekAnalysis analysis;

  /// [gameId]'s section of [analysis]; null when the Desk has not written it.
  static GameRead? of(WeekAnalysis? analysis, String gameId) {
    final s = analysis?.sections.where((s) => s.gameId == gameId).firstOrNull;
    return s == null ? null : GameRead(section: s, analysis: analysis!);
  }

  Iterable<ReadFact> kind(String k) =>
      section.readFacts.where((f) => f.kind == k);
  ReadFact? one(String k) => kind(k).firstOrNull;
}

/// The Read tab: the game's read once the week's analysis is loaded, its
/// loading state before, and the Desk's waiting note for a game it has not
/// written.
class GameReadTab extends StatefulWidget {
  const GameReadTab({
    super.key,
    required this.reading,
    required this.repository,
    required this.onOpenProp,
    required this.onOpenPlayer,
    required this.onNumbers,
    this.asOf,
    this.onChoose,
    this.research,
  });
  final GameReading reading;
  final WeekAnalysisRepository repository;

  /// Where the Desk's published research is read: the site's datastore
  /// unless given another (tests).
  final ResearchReportRepository? research;
  final ValueChanged<String> onOpenProp;
  final ValueChanged<ReadingPlayer> onOpenPlayer;
  final VoidCallback onNumbers;

  /// The version the reader chose once the game is under way (`pregame`,
  /// `q1`, `half`, `q3`, `final`); none is the newest the Desk has written.
  final String? asOf;
  final ValueChanged<String?>? onChoose;

  @override
  State<GameReadTab> createState() => _GameReadTabState();
}

class _GameReadTabState extends State<GameReadTab> {
  Future<WeekAnalysis?>? future;
  String? key;

  Future<WeekAnalysis?> load({bool retry = false}) {
    final r = widget.reading, k = '${r.season}|${r.week}';
    if (retry || key != k || future == null) {
      key = k;
      future = widget.repository.latest(season: r.season, week: r.week);
    }
    return future!;
  }

  /// Once the game is under way the report has versions (owner 2026-09-30):
  /// Pregame, then the Desk's report at the end of Q1, the half, Q3 and the
  /// final, each read from the live folder once written.
  @override
  Widget build(BuildContext context) {
    // The Desk's published research is written from the game's current
    // forecast (its edition cut as the forecast publishes), marginal ones
    // included (owner 2026-10-21: "reports are generated but not showing in
    // the app"). Without one, a marginal forecast says so rather than borrow
    // the week analysis's write-up, which was written from another run.
    final fallback = widget.reading.isMarginal ? _unwritten : _legacy;
    if (QuantlayLiveScope.maybeOf(context)?.preview == true) {
      return fallback(context);
    }
    return PublishedResearchReport(
      key: ValueKey('research-report-${widget.reading.gameId}'),
      gameId: widget.reading.gameId,
      asOf: widget.asOf,
      onChoose: widget.onChoose,
      repository: widget.research,
      fallback: fallback,
      numbers: (context, rail) => ReportNumbers(reading: widget.reading, rail: rail),
    );
  }

  Widget _unwritten(BuildContext context) => ReadingSection(
    kicker: 'Report',
    child: ReadingCard(
      child: Text(
        'The Desk has not written this forecast yet.',
        style: context.qlType.body,
      ),
    ),
  );

  Widget _legacy(BuildContext context) {
    final feed = QuantlayLiveScope.maybeOf(context);
    final entry = feed == null || feed.preview
        ? null
        : feed.liveFor(widget.reading.gameId);
    final repo = feed?.liveSummaries;
    if (entry == null || repo == null || entry.phase == LivePhase.pregame) {
      return _pregame(context);
    }
    return LiveReportVersions(
      reading: widget.reading,
      entry: entry,
      repository: repo,
      asOf: widget.asOf,
      onChoose: widget.onChoose,
      pregame: _pregame,
      onOpenProp: widget.onOpenProp,
      onOpenPlayer: widget.onOpenPlayer,
      onNumbers: widget.onNumbers,
    );
  }

  Widget _pregame(BuildContext context) => FutureBuilder<WeekAnalysis?>(
    future: load(),
    builder: (context, snap) {
      if (snap.connectionState != ConnectionState.done) {
        return const LoadingSurface(
          label: 'Reading the Desk’s write-up',
          height: 320,
        );
      }
      if (snap.hasError) {
        return LoadingSurface(
          label: 'The report',
          height: 200,
          error: 'The report could not be opened.',
          onRetry: () => setState(() => load(retry: true)),
        );
      }
      final read = GameRead.of(snap.data, widget.reading.gameId);
      if (read == null) {
        return ReadingSection(
          kicker: 'Report',
          child: ReadingCard(
            child: Text(
              'The Desk has not written this game yet. It writes each game '
              'from its reading once the reading is published.',
              style: context.qlType.body,
            ),
          ),
        );
      }
      return GameReadView(
        read: read,
        reading: widget.reading,
        onOpenProp: widget.onOpenProp,
        onOpenPlayer: widget.onOpenPlayer,
        onNumbers: widget.onNumbers,
      );
    },
  );
}

/// A game's read, laid out the same for every game: the headline and the
/// game's figures (who wins in 100 sims, the total against the board, the
/// spread, overtime; the final once played), the Desk's story, the lines it
/// names, and the quarterbacks' clocks against tonight's play-callers.
class GameReadView extends StatelessWidget {
  const GameReadView({
    super.key,
    required this.read,
    required this.reading,
    required this.onOpenProp,
    required this.onOpenPlayer,
    required this.onNumbers,
    this.footnote,
    this.after = const [],
  });
  final GameRead read;
  final GameReading reading;
  final ValueChanged<String> onOpenProp;
  final ValueChanged<ReadingPlayer> onOpenPlayer;
  final VoidCallback onNumbers;

  /// Where the numbers come from; tonight's reading unless a live report
  /// says the reruns.
  final String? footnote;

  /// Sections after the story (a live report's "what moved").
  final List<Widget> after;

  @override
  Widget build(BuildContext context) {
    final s = read.section, a = read.analysis, type = context.qlType;
    final props = read.kind('prop').toList(),
        clocks = read.kind('clock').toList();
    final written = a.generatedAt == null ? null : _ago(a.generatedAt!);
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.roomy,
      children: [
        ReadingSection(
          kicker: 'Report',
          title: s.title,
          note: [
            ?s.kicker,
            'by ${a.writer}${written == null ? '' : ', $written'}',
          ].join(' · '),
          child: ReadingCard(
            child: _Figures(read: read, reading: reading),
          ),
        ),
        // The story at a reading measure.
        Align(
          alignment: Alignment.topLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: type.measure),
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.base,
              children: [
                for (final (i, p) in s.body.indexed)
                  Text(p, style: i == 0 ? type.bodyLarge : type.body),
              ],
            ),
          ),
        ),
        ...after,
        if (props.isNotEmpty)
          ReadingSection(
            kicker: 'The lines it names',
            child: ReadingCard(
              child: QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.tight,
                children: [
                  for (final f in props)
                    _PropLine(
                      fact: f,
                      onOpen: f.propId == null
                          ? null
                          : () => onOpenProp(f.propId!),
                    ),
                ],
              ),
            ),
          ),
        if (clocks.isNotEmpty)
          ReadingSection(
            kicker: 'The quarterbacks’ clocks',
            child: ReadingCard(
              child: QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.base,
                children: [
                  for (final f in clocks)
                    _ClockLine(
                      fact: f,
                      onOpen: f.playerId == null
                          ? null
                          : () => onOpenPlayer(
                              ReadingPlayer(
                                id: f.playerId!,
                                name: f.player ?? '',
                                team: f.team ?? '',
                                position: 'QB',
                              ),
                            ),
                    ),
                ],
              ),
            ),
          ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 4,
          children: [
            Text(
              footnote ??
                  'Every number is from tonight’s reading. Counts are in 100 '
                      'sims; nothing here is a price.',
              style: type.caption,
            ),
            TextButton.icon(
              onPressed: onNumbers,
              icon: const Icon(Icons.arrow_forward, size: 18),
              label: const Text('The numbers'),
            ),
          ],
        ),
      ],
    );
  }
}

String _ago(DateTime at) {
  final d = DateTime.now().toUtc().difference(at.toUtc());
  if (d.inMinutes < 60) return 'written ${math.max(d.inMinutes, 1)} min ago';
  if (d.inHours < 24) return 'written ${d.inHours} h ago';
  return 'written ${d.inDays} ${d.inDays == 1 ? 'day' : 'days'} ago';
}

String _num(double v) =>
    v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

/// The game's figures: who wins in 100 sims as one split bar, then the
/// total against the board, the spread, overtime, and the final once played.
class _Figures extends StatelessWidget {
  const _Figures({required this.read, required this.reading});
  final GameRead read;
  final GameReading reading;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    // The write-up's own figures first; where an older write-up carries none
    // (owner 2026-09-30: "is that blank white line supposed to be there"),
    // the reading it was written from fills them, so the card is never empty.
    final g = reading.game, settled = reading.settlement;
    final wins = {for (final f in read.kind('win')) f.team: f.value};
    final away = wins[reading.away] ?? g.win[reading.away]?.toDouble();
    final home = wins[reading.home] ?? g.win[reading.home]?.toDouble();
    final total = read.one('total')?.value ?? g.total?.middle;
    final boardTotal = read.one('boardTotal')?.value ?? g.board?.total;
    final spread = read.one('boardSpread');
    final (spreadTeam, spreadLine) = spread?.value != null
        ? (spread!.team, spread.value)
        : (g.board?.favourite, g.board?.spread);
    final overtime = read.one('overtime')?.value ?? g.overtime?.toDouble();
    final finals = {for (final f in read.kind('final')) f.team: f.value};
    final finalAway =
        finals[reading.away] ?? settled?.away.toDouble();
    final finalHome =
        finals[reading.home] ?? settled?.home.toDouble();
    final tiles = [
      if (finalAway != null && finalHome != null)
        (
          'Final',
          '${reading.away} ${_num(finalAway)} · '
              '${reading.home} ${_num(finalHome)}',
        ),
      if (total != null) (
        'Total, middle',
        '${_num(total)} points'
            '${boardTotal == null ? '' : ' · board ${_num(boardTotal)}'}',
      ),
      if (spreadLine case final v?)
        ('Board spread', '${spreadTeam ?? ''} ${v > 0 ? '+' : ''}${_num(v)}'),
      if (overtime != null) ('Overtime', '${overtime.round()} in 100'),
    ];
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.base,
      children: [
        if (away != null && home != null)
          _WinSplit(
            away: teamName(reading, reading.away),
            home: teamName(reading, reading.home),
            awayCode: reading.away,
            homeCode: reading.home,
            awayWins: away.round(),
            homeWins: home.round(),
          ),
        if (tiles.isNotEmpty)
          Wrap(
            spacing: 24,
            runSpacing: 12,
            children: [
              for (final (label, value) in tiles)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label, style: type.caption),
                    Text(value, style: type.dataStrong),
                  ],
                ),
            ],
          ),
      ],
    );
  }
}

/// Who wins, as one bar split at the sims' count: the side more sims have
/// winning wears the over's ink; on the game's page each half wears its
/// team's colour.
class _WinSplit extends StatelessWidget {
  const _WinSplit({
    required this.away,
    required this.home,
    required this.awayCode,
    required this.homeCode,
    required this.awayWins,
    required this.homeWins,
  });
  final String away, home, awayCode, homeCode;
  final int awayWins, homeWins;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, ink = QuantlayReadingColors.of(context);
    final bars = QuantlayBarTokens.of(context);
    final lead = awayWins == homeWins ? null : awayWins > homeWins;
    Color tone(bool awaySide) => lead == null
        ? ink.close
        : lead == awaySide
        ? ink.over
        : ink.dotRest;
    return Semantics(
      label: '$away win $awayWins in 100 sims, $home win $homeWins in 100 sims',
      excludeSemantics: true,
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.tight,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: Text(away, style: type.label)),
              Text('in 100 sims', style: type.caption),
              Expanded(
                child: Text(home, style: type.label, textAlign: TextAlign.end),
              ),
            ],
          ),
          Row(
            children: [
              _OutOfHundred(awayWins, color: tone(true)),
              const SizedBox(width: 12),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(5),
                  child: SizedBox(
                    height: 10,
                    child: Row(
                      // The bar's height reaches its halves.
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: math.max(awayWins, 1),
                          child: ColoredBox(
                            color: bars.teamBar(awayCode, tone(true)),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Expanded(
                          flex: math.max(homeWins, 1),
                          child: ColoredBox(
                            color: bars.teamBar(homeCode, tone(false)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              _OutOfHundred(homeWins, color: tone(false)),
            ],
          ),
        ],
      ),
    );
  }
}

/// A win count drawn large with a small "/100" after it, so it never reads
/// as a score (owner 2026-09-30).
class _OutOfHundred extends StatelessWidget {
  const _OutOfHundred(this.value, {required this.color});
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$value', style: type.dataLarge.copyWith(color: color)),
          TextSpan(text: '/100', style: type.caption.copyWith(color: color)),
        ],
      ),
      maxLines: 1,
    );
  }
}

/// A line the read names: the player, the market and its line, and the
/// lean in 100 sims (with how it settled, once played). Opens the prop.
class _PropLine extends StatelessWidget {
  const _PropLine({required this.fact, this.onOpen});
  final ReadFact fact;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final f = fact,
        type = context.qlType,
        ink = QuantlayReadingColors.of(context);
    final side = (f.side ?? '').toLowerCase();
    final lean = side == 'over'
        ? ink.over
        : side == 'under'
        ? ink.under
        : ink.close;
    final settled = f.settled;
    return Semantics(
      button: onOpen != null,
      label:
          '${f.player}, ${f.words} ${f.value == null ? '' : _num(f.value!)}: '
          '$side ${f.per100} in 100 sims'
          '${settled == null
              ? ''
              : settled.hit == null
              ? ', push'
              : settled.hit!
              ? ', hit'
              : ', missed'}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(context.qlShapes.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          child: Row(
            spacing: 12,
            children: [
              if (f.playerId != null)
                PlayerAvatar(
                  player: ReadingPlayer(
                    id: f.playerId!,
                    name: f.player ?? '',
                    team: f.team ?? '',
                    position: f.position,
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      f.player ?? f.label,
                      style: type.label,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${f.words ?? ''}${f.value == null ? '' : ' · ${_num(f.value!)}'}',
                      style: type.caption,
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    side.isEmpty
                        ? ''
                        : '${side[0].toUpperCase()}${side.substring(1)}',
                    style: type.label.copyWith(color: lean),
                  ),
                  Text(
                    settled == null
                        ? '${f.per100} in 100'
                        : '${settled.hit == null
                                  ? 'Push'
                                  : settled.hit!
                                  ? 'Hit'
                                  : 'Missed'}'
                              '${settled.value == null ? '' : ', ${_num(settled.value!)}'}',
                    style: type.dataStrong,
                  ),
                ],
              ),
              if (onOpen != null)
                Icon(
                  Icons.chevron_right,
                  color: context.qlScheme.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A starting quarterback's clock: how soon half his throws are out, how
/// many leave before 2.5 seconds against the league, and what tonight's
/// defensive play-caller's defenses did to every passer. Opens his sheet.
class _ClockLine extends StatelessWidget {
  const _ClockLine({required this.fact, this.onOpen});
  final ReadFact fact;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final f = fact, type = context.qlType, a = f.against;
    final lines = [
      if (f.value != null)
        'Half his throws are out by ${f.value!.toStringAsFixed(2)} seconds'
            '${f.quick == null ? '' : '; ${f.quick} in 100 leave before 2.5 seconds'
                      '${f.leagueQuick == null ? '' : ' (league ${f.leagueQuick})'}'}.',
      if (a != null)
        'Against ${a.name}’s defenses, passers threw '
            '${a.seconds.abs() < .005 ? 'on their usual clock' : '${a.seconds.abs().toStringAsFixed(2)} seconds ${a.seconds > 0 ? 'later' : 'sooner'} than usual'}'
            '${a.completion == null ? '' : ' and completed ${a.completion!.abs().toStringAsFixed(1)} ${a.completion! >= 0 ? 'more' : 'fewer'} in 100 at the same clock'}. '
            '${a.meetings == 0 ? 'He has not faced them.' : 'He has faced them ${a.meetings == 1 ? 'once' : '${a.meetings} times'}.'}',
    ];
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(context.qlShapes.md),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Expanded(
              child: QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.hair,
                children: [
                  Text(
                    '${f.player ?? ''} · ${f.team ?? ''}',
                    style: type.label,
                  ),
                  for (final l in lines) Text(l, style: type.body),
                ],
              ),
            ),
            if (onOpen != null)
              Icon(
                Icons.chevron_right,
                color: context.qlScheme.onSurfaceVariant,
              ),
          ],
        ),
      ),
    );
  }
}

