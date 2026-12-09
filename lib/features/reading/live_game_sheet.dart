import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../platform/apple_surfaces.dart';
import '../../platform/external_link.dart';
import '../../theme.dart';
import '../../widgets/team_crest.dart';
import '../landing/hero_card.dart' show HeroCardFrame;
import '../live/espn_game_sheet.dart';
import '../live/game_live_activities.dart';
import 'reading_marks.dart' show LivePip;

/// The game while it is played, as ESPN tells it (owner 2026-10-15: "for
/// live we need to pull box score from espn and display that instead of
/// this … pull highlights as well if available"): it stands where the
/// before-kickoff card stood, on the same card. The score by quarter with
/// the ball marked, the drive, ESPN's highlights when it has any, the
/// scoring, both teams' numbers and each side's leaders. A part ESPN has not
/// served is left out. In the iOS app the game can go on the Lock Screen
/// from here ([GameLiveActivities]).
class LiveGameSheet extends StatefulWidget {
  const LiveGameSheet({super.key, required this.gameId, required this.sheet});

  /// The game's own id: the Lock Screen's link back and its live count.
  final String gameId;
  final EspnGameSheet sheet;

  @override
  State<LiveGameSheet> createState() => _LiveGameSheetState();
}

class _LiveGameSheetState extends State<LiveGameSheet> {
  /// Every team stat ESPN gives, past the ones the box leads with.
  bool allStats = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.sheet, type = context.qlType;
    final quiet = context.qlScheme.onSurfaceVariant;
    final ink = QuantlayReadingColors.of(context);
    Widget heading(String words) => Semantics(
      header: true,
      child: Text(words, style: type.kicker.copyWith(color: quiet)),
    );
    final stats = allStats
        ? s.stats
        : [
            for (final name in EspnGameSheet.leading)
              ?s.stats.where((x) => x.name == name).firstOrNull,
          ];
    return HeroCardFrame(
      card: true,
      child: Padding(
        key: ValueKey('live-game-sheet-${s.event}'),
        padding: context.qlSpacing.cardPadding,
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          gap: QSpace.roomy,
          children: [
            Row(
              spacing: 8,
              children: [
                if (s.live) LivePip(color: ink.under),
                Expanded(
                  child: Text(
                    s.live ? 'Live · Box score' : 'Box score',
                    style: type.kicker.copyWith(color: s.live ? ink.under : quiet),
                  ),
                ),
                if (s.detail case final detail?)
                  Text(
                    detail,
                    key: const ValueKey('live-game-detail'),
                    style: type.dataStrong,
                  ),
                if (AppleSurfaces.available && !s.over)
                  _LockScreenToggle(gameId: widget.gameId, sheet: s),
              ],
            ),
            _LineScore(sheet: s),
            if (s.drive != null || s.lastPlay != null)
              QColumn(
                crossAxisAlignment: CrossAxisAlignment.start,
                gap: QSpace.hair,
                children: [
                  heading(
                    s.possession == null
                        ? 'The drive'
                        : '${s.possession!.code} ball',
                  ),
                  if (s.drive case final drive?)
                    Text(drive, style: type.dataStrong),
                  if (s.lastPlay case final play?)
                    Text(
                      play,
                      key: const ValueKey('live-game-last-play'),
                      style: type.body,
                    ),
                ],
              ),
            if (s.highlights.isNotEmpty)
              QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.tight,
                children: [
                  heading('Highlights'),
                  _Highlights(highlights: s.highlights),
                ],
              ),
            if (s.scoring.isNotEmpty)
              QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.tight,
                children: [
                  heading('Scoring'),
                  for (final (i, p) in s.scoring.indexed) ...[
                    if (i > 0)
                      const Divider(),
                    _ScoringRow(play: p),
                  ],
                ],
              ),
            if (stats.isNotEmpty)
              QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.tight,
                children: [
                  heading('Team stats'),
                  _TeamStats(sheet: s, stats: stats),
                  if (s.stats.length > stats.length || allStats)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton(
                        key: const ValueKey('live-game-all-stats'),
                        // Level with the stats above it.
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(0, 48),
                          alignment: AlignmentDirectional.centerStart,
                        ),
                        onPressed: () => setState(() => allStats = !allStats),
                        child: Text(allStats ? 'Fewer stats' : 'All team stats'),
                      ),
                    ),
                ],
              ),
            if (s.leaders.isNotEmpty)
              QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.tight,
                children: [
                  heading('Leaders'),
                  for (final l in s.leaders) _LeaderRow(sheet: s, leader: l),
                ],
              ),
            Text('From ESPN', style: type.caption.copyWith(color: quiet)),
          ],
        ),
      ),
    );
  }
}

/// The score by quarter: each side's crest and code, the ball marked, its
/// points each quarter (overtime after the fourth) and its total.
class _LineScore extends StatelessWidget {
  const _LineScore({required this.sheet});
  final EspnGameSheet sheet;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, quiet = context.qlScheme.onSurfaceVariant;
    final s = sheet;
    final periods = [
      4,
      s.away.quarters.length,
      s.home.quarters.length,
    ].reduce((a, b) => a > b ? a : b);
    String period(int i) => i < 4 ? '${i + 1}' : (i == 4 ? 'OT' : 'OT${i - 3}');
    Widget cell(String words, TextStyle style) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(words, textAlign: TextAlign.center, style: style),
    );
    TableRow side(EspnTeamLine t) => TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            spacing: 8,
            children: [
              QTeamCrest(t.code, size: 22),
              Text(t.code, style: type.label),
              if (t.possession)
                Icon(
                  Icons.sports_football,
                  key: ValueKey('live-game-ball-${t.code}'),
                  size: 14,
                  semanticLabel: 'has the ball',
                  color: QuantlayReadingColors.of(context).under,
                ),
            ],
          ),
        ),
        for (var i = 0; i < periods; i++)
          cell(i < t.quarters.length ? t.quarters[i] : '–', type.data),
        cell('${t.score ?? '–'}', type.dataStrong),
      ],
    );
    return Table(
      key: const ValueKey('live-game-line-score'),
      columnWidths: {
        0: const FlexColumnWidth(2.4),
        for (var i = 1; i <= periods + 1; i++) i: const FlexColumnWidth(),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          children: [
            const SizedBox.shrink(),
            for (var i = 0; i < periods; i++)
              cell(period(i), type.kicker.copyWith(color: quiet)),
            cell('T', type.kicker.copyWith(color: quiet)),
          ],
        ),
        side(s.away),
        side(s.home),
      ],
    );
  }
}

/// ESPN's highlights, side by side: each a picture with its length, its
/// headline beneath; a tap plays it where ESPN does.
class _Highlights extends StatelessWidget {
  const _Highlights({required this.highlights});
  final List<EspnHighlight> highlights;

  static String length(int seconds) =>
      '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    final surfaces = QuantlaySurfaces.of(context);
    const width = 220.0;
    return SizedBox(
      // The picture, then two lines of headline.
      height: width * 9 / 16 + 48,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: highlights.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final h = highlights[i];
          return Semantics(
            button: true,
            label: 'Play highlight: ${h.headline}',
            excludeSemantics: true,
            child: InkWell(
              key: ValueKey('live-game-highlight-$i'),
              borderRadius: BorderRadius.circular(QuantlaySurfaces.tileRadius),
              onTap: () => openExternalLink(Uri.parse(h.url)),
              child: SizedBox(
                width: width,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(
                        QuantlaySurfaces.tileRadius,
                      ),
                      child: AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ColoredBox(color: surfaces.tile),
                            if (h.thumbnail case final picture?)
                              Image.network(
                                picture,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const SizedBox.shrink(),
                              ),
                            Center(
                              child: DecoratedBox(
                                // The scheme's inverse pair, as the tooltips
                                // and the frame readout wear over content.
                                decoration: BoxDecoration(
                                  color: scheme.inverseSurface.withValues(
                                    alpha: .72,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(6),
                                  child: Icon(
                                    Icons.play_arrow,
                                    color: scheme.onInverseSurface,
                                    size: 28,
                                  ),
                                ),
                              ),
                            ),
                            if (h.seconds case final seconds?)
                              Positioned(
                                right: 6,
                                bottom: 6,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: scheme.inverseSurface.withValues(
                                      alpha: .86,
                                    ),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 1,
                                    ),
                                    child: Text(
                                      length(seconds),
                                      style: type.caption.copyWith(
                                        color: scheme.onInverseSurface,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Text(
                      h.headline,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: type.label,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A score: when and who, ESPN's words for it, and the score after it.
class _ScoringRow extends StatelessWidget {
  const _ScoringRow({required this.play});
  final EspnScoringPlay play;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, quiet = context.qlScheme.onSurfaceVariant;
    final p = play;
    final when = [
      if (p.period case final q?) q <= 4 ? 'Q$q' : 'OT',
      ?p.clock,
    ].join(' ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          if (p.team case final team?) QTeamCrest(team, size: 22),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  [when, if (p.kind.isNotEmpty) p.kind].join(' · '),
                  style: type.kicker.copyWith(color: quiet),
                ),
                Text(p.text, style: type.body),
              ],
            ),
          ),
          if (p.away != null && p.home != null)
            Text('${p.away}–${p.home}', style: type.dataStrong),
        ],
      ),
    );
  }
}

/// Both teams' numbers, a stat a row: the away side's, the stat, the home
/// side's.
class _TeamStats extends StatelessWidget {
  const _TeamStats({required this.sheet, required this.stats});
  final EspnGameSheet sheet;
  final List<EspnStat> stats;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, quiet = context.qlScheme.onSurfaceVariant;
    return Table(
      key: const ValueKey('live-game-team-stats'),
      columnWidths: const {
        0: FlexColumnWidth(),
        1: FlexColumnWidth(2),
        2: FlexColumnWidth(),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(sheet.away.code, style: type.kicker.copyWith(color: quiet)),
            ),
            const SizedBox.shrink(),
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                sheet.home.code,
                textAlign: TextAlign.end,
                style: type.kicker.copyWith(color: quiet),
              ),
            ),
          ],
        ),
        for (final x in stats)
          TableRow(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Text(x.away, style: type.data),
              ),
              Text(
                x.label,
                textAlign: TextAlign.center,
                style: type.caption.copyWith(color: quiet),
              ),
              Text(x.home, textAlign: TextAlign.end, style: type.data),
            ],
          ),
      ],
    );
  }
}

/// A category's leaders: its name, then each side's player and ESPN's line.
class _LeaderRow extends StatelessWidget {
  const _LeaderRow({required this.sheet, required this.leader});
  final EspnGameSheet sheet;
  final EspnLeader leader;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, quiet = context.qlScheme.onSurfaceVariant;
    Widget side(String code, EspnLeaderLine? l) => l == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                QTeamCrest(code, size: 18),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: l.name, style: type.label),
                        TextSpan(
                          text: '  ${l.line}',
                          style: type.caption.copyWith(color: quiet),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(leader.label, style: type.label.copyWith(color: quiet)),
        side(sheet.away.code, leader.away),
        side(sheet.home.code, leader.home),
      ],
    );
  }
}

/// The game on the Lock Screen and in the Dynamic Island, or off them: M3's
/// toggle icon button, filled while it is on. Where iOS has Live Activities
/// turned off, the reader is told where to turn them on.
class _LockScreenToggle extends StatelessWidget {
  const _LockScreenToggle({required this.gameId, required this.sheet});
  final String gameId;
  final EspnGameSheet sheet;

  @override
  Widget build(BuildContext context) {
    final live = GameLiveActivities.shared;
    return ListenableBuilder(
      listenable: live,
      builder: (context, _) {
        final on = live.following(gameId);
        return IconButton(
          key: const ValueKey('live-game-lock-screen'),
          isSelected: on,
          tooltip: on ? 'Take off the Lock Screen' : 'Follow on the Lock Screen',
          icon: const Icon(Icons.screen_lock_portrait_outlined),
          selectedIcon: const Icon(Icons.screen_lock_portrait),
          onPressed: () async {
            if (on) return live.unfollow(gameId);
            final followed = await live.follow(gameId, sheet);
            if (!followed && context.mounted) {
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                const SnackBar(
                  content: Text(
                    'Turn on Live Activities for Quantlay in Settings to follow the game on the Lock Screen.',
                  ),
                ),
              );
            }
          },
        );
      },
    );
  }
}
