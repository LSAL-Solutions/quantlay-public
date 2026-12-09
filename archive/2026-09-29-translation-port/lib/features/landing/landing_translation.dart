import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart';
import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../../widgets/surface.dart';
import '../../widgets/team_identity_mark.dart';
import '../reading/game_reading.dart';
import '../reading/reading_charts.dart';
import '../reading/reading_marks.dart';
import '../reading/reading_sections.dart' show teamName;
import 'landing_scrub.dart';

/// The landing's sections from the translation-layer design (the Landing
/// boards): the statement, the difference, what you get, how it works, the
/// track record and tonight on the field. Motion is scrubbed by the page's
/// own scroll ([LandingScrub]) and moves by transform and clip only, never
/// a fade over a large area (the CanvasKit rule); under reduced motion
/// every section stands at its end.

String _fmt(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// A landing section's head: the copper kicker and the headline, on the
/// landing's one left edge.
class LandingHead extends StatelessWidget {
  const LandingHead({super.key, required this.kicker, required this.title});
  final String kicker, title;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.start,
      gap: QSpace.hair,
      children: [
        Text(
          kicker.toUpperCase(),
          style: type.compactKicker.copyWith(
            color: QuantlayLandingTokens.of(context).copper,
          ),
        ),
        Semantics(
          header: true,
          headingLevel: 2,
          child: Text(title, style: type.headline),
        ),
      ],
    );
  }
}

/// The statement: "Hit rates look back. We play tonight's game 8,192
/// times." Its lines light in reading order as the section crosses the
/// screen (colour, not opacity); the past stays in the quiet ink.
class LandingStatement extends StatelessWidget {
  const LandingStatement({super.key, this.sims = 8192});
  final int sims;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    final tokens = QuantlayLandingTokens.of(context);
    final compact = QCompact.of(context);
    final big = (compact ? type.compactTitle : type.displayLarge).copyWith(
      height: 1.05,
    );
    final number = (compact
        ? type.dataLarge
        : type.dataLarge.copyWith(fontSize: 96));
    final sims_ = sims.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+$)'),
      (m) => '${m[1]},',
    );
    return LandingScrub(
      maxWidth: 1200,
      builder: (context, animation) => AnimatedBuilder(
        animation: animation,
        builder: (context, _) {
          final progress = animation.value;
          // Four beats: each lights over its own stretch of the scroll.
          Color ink(int beat, Color lit) => Color.lerp(
            scheme.onSurfaceVariant.withValues(alpha: .35),
            lit,
            ((progress * 5) - beat).clamp(0.0, 1.0),
          )!;
          return Semantics(
            label:
                'Hit rates look back. We play tonight’s game $sims_ times, from the players up, and show you how often each prop hits, and why.',
            excludeSemantics: true,
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.start,
              gap: QSpace.snug,
              children: [
                Text(
                  'Hit rates look back.',
                  style: big.copyWith(color: ink(0, scheme.onSurfaceVariant)),
                ),
                Text(
                  'We play tonight’s game',
                  style: big.copyWith(color: ink(1, scheme.onSurface)),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  spacing: context.qlSpacing.horizontal(QSpace.snug),
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: ink(2, tokens.copper),
                            width: 3,
                          ),
                        ),
                      ),
                      child: Text(
                        sims_,
                        style: number.copyWith(color: ink(2, tokens.copper)),
                      ),
                    ),
                    Text(
                      'times.',
                      style: big.copyWith(color: ink(2, scheme.onSurface)),
                    ),
                  ],
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Text(
                    'From the players up, and we show you how often each prop hits, and why.',
                    style: (compact ? type.compactBody : type.bodyLarge)
                        .copyWith(color: ink(3, scheme.onSurfaceVariant)),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The prop whose history and tonight's sims disagree most: the week's
/// showcase for "same prop, two answers".
ReadingProp? disagreement(GameReading r) {
  ReadingProp? best;
  var gap = 0.0;
  for (final p in r.props) {
    final past = p.past;
    if (past == null || past.window < 8 || p.binary) continue;
    final history = past.over / past.window;
    final sims = p.lean.over / 100;
    final d = (history - sims).abs();
    if (d > gap) {
      gap = d;
      best = p;
    }
  }
  return best;
}

/// Same prop, two answers: what a hit rate sees (his last games against the
/// line) against what tonight's sims see (twenty dots), and why they
/// disagree. The sims' card swings down from behind the history's as the
/// section arrives (a gatefold, by transform).
class LandingDifference extends StatelessWidget {
  const LandingDifference({super.key, required this.reading});
  final GameReading reading;
  @override
  Widget build(BuildContext context) {
    final p = disagreement(reading);
    if (p == null) return const SizedBox.shrink();
    final type = context.qlType;
    final tokens = QuantlayLandingTokens.of(context);
    final past = p.past!;
    final wide = !QCompact.of(context);
    final side = p.lean.side == LeanSide.over ? 'over' : 'under';
    final history = QSurface(
      role: QSurfaceRole.sheet,
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          Text(
            'A HIT RATE SEES · HIS LAST ${past.window} GAMES',
            style: type.kicker,
          ),
          PastBars(past: past, line: p.line, unit: p.words, height: 96),
          Text(
            '${past.over} of ${past.window} went over · “looks like an ${past.over * 2 >= past.window ? 'over' : 'under'}”',
            style: type.label,
          ),
        ],
      ),
    );
    final sims = QSurface(
      role: QSurfaceRole.sheet,
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          Text(
            'QUANTLAY SEES · TONIGHT, PLAYED ${reading.sims} TIMES',
            style: type.kicker.copyWith(color: tokens.copper),
          ),
          DotStrip(under: p.lean.under),
          Text('Each dot = 5 of 100 simulated games', style: type.caption),
          Row(
            children: [
              Expanded(
                child: Text('${p.lean.over} in 100 go over', style: type.label),
              ),
              LeanMark(p.lean, dense: true),
            ],
          ),
          if (p.reasons.isNotEmpty)
            Text(
              'Why they disagree: ${p.reasons.first.text}',
              style: type.body,
            ),
        ],
      ),
    );
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.roomy,
      children: [
        const LandingHead(
          kicker: 'The difference',
          title: 'Same prop. Two answers.',
        ),
        Text(
          '${p.player.name}, ${p.words}, line ${_fmt(p.line)}. Tonight’s sims lean $side.',
          style: type.body,
        ),
        LandingScrub(
          maxWidth: 1200,
          builder: (context, progress) {
            // The sims' card swings down from its hinge (the history's
            // foot): 12° back to flat over the first half of the section.
            final swing = AnimatedBuilder(
              animation: progress,
              child: sims,
              builder: (context, child) {
                final t = Curves.easeOutCubic.transform(
                  (progress.value * 2).clamp(0.0, 1.0),
                );
                return Transform(
                  alignment: Alignment.topCenter,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, .001)
                    ..rotateX((1 - t) * 12 * math.pi / 180)
                    ..translateByDouble(0, (1 - t) * -24, 0, 1),
                  child: child,
                );
              },
            );
            return wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: context.qlSpacing.horizontal(QSpace.section),
                    children: [
                      Expanded(child: history),
                      Expanded(child: swing),
                    ],
                  )
                : QColumn(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    gap: QSpace.snug,
                    children: [history, swing],
                  );
          },
        ),
      ],
    );
  }
}

/// What you get: four things a hit rate does not give, each with tonight's
/// own number.
class LandingValue extends StatelessWidget {
  const LandingValue({super.key, this.reading});
  final GameReading? reading;
  @override
  Widget build(BuildContext context) {
    final r = reading;
    final type = context.qlType;
    final qb = r?.game.edges.where((e) => e.key == 'quarterbacks').firstOrNull;
    final halftime = r?.game.scripts
        .where((s) => s.key == 'away_lead_half' || s.key == 'home_lead_half')
        .fold<ReadingScript?>(
          null,
          (a, s) => a == null || s.share > a.share ? s : a,
        );
    final together = [
      for (final id in r?.game.featured ?? const <String>[])
        if (r!.prop(id)?.together case final t? when t.isNotEmpty)
          (r.prop(id)!, t.first),
    ].firstOrNull;
    final featured = r == null || r.game.featured.isEmpty
        ? null
        : r.prop(r.game.featured.first);
    Widget card(String n, String title, String body, [String? figure]) =>
        QSurface(
          role: QSurfaceRole.sheet,
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.tight,
            children: [
              Text(
                n,
                style: type.data.copyWith(
                  color: QuantlayLandingTokens.of(context).copper,
                ),
              ),
              Text(title, style: type.label),
              Text(body, style: type.body),
              if (figure != null) Text(figure, style: type.dataStrong),
            ],
          ),
        );
    final cards = [
      card(
        '01',
        'Tonight’s matchup, not last month’s',
        'The quarterback who starts, the defense he faces, the plays his coach calls.',
        qb == null || qb.neutral ? null : qb.text,
      ),
      card(
        '02',
        'The why, in plain words',
        'Up to three reasons for every lean, each with a real number.',
        featured == null || featured.reasons.isEmpty
            ? null
            : featured.reasons.first.text,
      ),
      card(
        '03',
        'What flips it',
        'The moments that swing a game, counted before they happen.',
        halftime == null || r == null
            ? null
            : '${halftime.name}: ${teamName(r, halftime.key == 'away_lead_half' ? r.away : r.home)} win ${halftime.win[halftime.key == 'away_lead_half' ? r.away : r.home]} in 100',
      ),
      card(
        '04',
        'Legs that move together',
        'Same-game combos counted in the same simulated games, not just multiplied.',
        together == null
            ? null
            : '${together.$2.both} in 100: ${together.$1.player.name} ${together.$1.lean.side == LeanSide.over ? 'over' : 'under'} and ${together.$2.withLabel}',
      ),
    ];
    final wide = MediaQuery.sizeOf(context).width >= 1100;
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.roomy,
      children: [
        const LandingHead(
          kicker: 'What you get',
          title: 'More than a hit rate',
        ),
        LandingScrub(
          maxWidth: 1200,
          builder: (context, progress) {
            // Each card rises into place in turn, within its own bounds.
            Widget rise(int i, Widget c) => AnimatedBuilder(
              animation: progress,
              child: c,
              builder: (context, child) => Transform.translate(
                offset: Offset(
                  0,
                  16 * (1 - ((progress.value * 4) - i * .6).clamp(0.0, 1.0)),
                ),
                child: child,
              ),
            );
            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: context.qlSpacing.horizontal(QSpace.base),
                children: [
                  for (final (i, c) in cards.indexed)
                    Expanded(child: rise(i, c)),
                ],
              );
            }
            return QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.snug,
              children: [for (final (i, c) in cards.indexed) rise(i, c)],
            );
          },
        ),
      ],
    );
  }
}

/// How it works: three steps.
class LandingSteps extends StatelessWidget {
  const LandingSteps({super.key, this.sims = 8192});
  final int sims;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final tokens = QuantlayLandingTokens.of(context);
    Widget step(int n, String title, String body) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: context.qlSpacing.horizontal(QSpace.snug),
      children: [
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: tokens.copper),
          ),
          child: Text(
            '$n',
            style: type.dataStrong.copyWith(color: tokens.copper),
          ),
        ),
        Expanded(
          child: QColumn(
            crossAxisAlignment: CrossAxisAlignment.start,
            gap: QSpace.hair,
            children: [
              Text(title, style: type.label),
              Text(body, style: type.body),
            ],
          ),
        ),
      ],
    );
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.roomy,
      children: [
        const LandingHead(
          kicker: 'How it works',
          title: 'Built from the players up',
        ),
        step(
          1,
          'Every player’s usual',
          'Workload, yards per touch, big plays, built from every snap he’s played.',
        ),
        step(
          2,
          'Tonight’s matchup',
          'The defense he faces, both coaching staffs, the quarterback who starts.',
        ),
        step(
          3,
          '$sims games, counted',
          'We play the game drive by drive, then count how often each prop hits. “70 in 100” means exactly that.',
        ),
      ],
    );
  }
}

/// The track record: the held-out season, one number per beat.
class LandingRecord extends StatelessWidget {
  const LandingRecord({super.key, this.record});
  final ReadingRecord? record;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final r = record;
    final season = r?.season ?? 2025;
    Widget beat(String n, String label, TextStyle style) => QColumn(
      crossAxisAlignment: CrossAxisAlignment.start,
      gap: QSpace.hair,
      children: [
        Text(n, style: style),
        Text(label, style: type.caption),
      ],
    );
    final wide = MediaQuery.sizeOf(context).width >= 760;
    final beats = [
      beat('${r?.games ?? 272}', 'games checked', type.dataLarge),
      beat(
        r?.playerWorkloads ?? '13,600+',
        'player workloads',
        type.dataMedium,
      ),
      beat('$season', 'held out of every fit', type.dataMedium),
    ];
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.roomy,
      children: [
        LandingHead(
          kicker: 'Track record',
          title: 'Tested on a season it never saw',
        ),
        wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: context.qlSpacing.horizontal(QSpace.section),
                children: [for (final b in beats) Expanded(child: b)],
              )
            : QColumn(
                crossAxisAlignment: CrossAxisAlignment.start,
                gap: QSpace.snug,
                children: beats,
              ),
        Text(
          r?.summary ?? 'Scores, player yards and workloads mostly landed where the model said, as often as it said.',
          style: type.body,
        ),
        Text(
          'No locks and no “edge” math: just how often each leg wins in tonight’s sims.',
          style: type.caption,
        ),
      ],
    );
  }
}

/// Tonight, on the field: the game at a glance, its biggest numbers set on
/// a field (who wins at midfield, each side's likeliest touchdowns in the
/// end zone they score in, the biggest lean drawn to scale along its
/// lane). The field unrolls under the scene card as the section arrives
/// (clip and a lay-back tilt, never a fade), and each plate opens in turn.
class LandingField extends StatelessWidget {
  const LandingField({super.key, required this.reading, required this.onOpen});
  final GameReading reading;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final r = reading, g = r.game, type = context.qlType;
    final compact = QCompact.of(context);
    final lead = g.win[r.away]! >= g.win[r.home]! ? r.away : r.home;
    // The biggest lean with a yardage to draw: a featured yards prop.
    ReadingProp? lean;
    for (final id in g.featured) {
      final p = r.prop(id);
      if (p != null && p.range != null && p.stat.endsWith('_YARDS')) {
        if (lean == null || p.lean.per100 > lean.lean.per100) lean = p;
      }
    }
    List<ReadingProp> tds(String team) => [
      ...r.props.where((p) => p.stat == 'ANYTIME_TD' && p.player.team == team),
    ]..sort((a, b) => b.lean.over.compareTo(a.lean.over));
    final swing = g.scripts
        .where(
          (s) =>
              s.key == (lead == r.away ? 'away_lead_half' : 'home_lead_half'),
        )
        .firstOrNull;
    final plates = <_Plate>[
      _Plate(
        'WHO WINS',
        '${g.win[lead]}',
        '${teamName(r, lead)} win',
        'Typical final ${r.away} ${_fmt(g.scoreMiddle[r.away]!)} – ${r.home} ${_fmt(g.scoreMiddle[r.home]!)}'
            '${g.board?.favourite == null ? '' : ' · the board: ${g.board!.favourite} ${_fmt(g.board!.spread!)}'}',
        highlight: true,
      ),
      if (lean != null)
        _Plate(
          'BIGGEST LEAN',
          '${lean.lean.per100}',
          '${lean.player.name} ${lean.lean.side == LeanSide.over ? 'over' : 'under'} ${_fmt(lean.line)} ${lean.words}',
          'His typical night: ${_fmt(lean.range!.middle)}',
        ),
      _Plate(
        'POINTS',
        _fmt(g.total.middle),
        'typical total',
        'Most sims ${_fmt(g.total.likely[0])}–${_fmt(g.total.likely[1])}'
            '${g.board?.total == null ? '' : ' · the board: ${_fmt(g.board!.total!)}'}',
        unit: 'points',
      ),
      if (swing != null)
        _Plate(
          'HALFTIME SWING',
          '${swing.win[lead]}',
          '${teamName(r, lead)} win when up at the half',
          'They are up in ${swing.share} of 100',
        ),
    ];
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.roomy,
      children: [
        LandingHead(
          kicker: 'Tonight',
          title:
              '${teamName(r, r.away)} at ${teamName(r, r.home)}, at a glance.',
        ),
        Text(
          '${r.sims} simulated games, read off the field.',
          style: type.body,
        ),
        LandingScrub(
          maxWidth: 1200,
          builder: (context, animation) => AnimatedBuilder(
            animation: animation,
            builder: (context, _) {
              final progress = animation.value;
              final open = Curves.easeOutCubic.transform(
                (progress / .45).clamp(0.0, 1.0),
              );
              // Plates open in quantised steps, so the field rebuilds a few
              // times on the way in, not every frame.
              final shown =
                  (((progress - .45) / .45 * (plates.length + 2)) * 4).round() /
                  4;
              final field = _Field(
                reading: r,
                lean: lean,
                tdAway: tds(r.away).take(2).toList(),
                tdHome: tds(r.home).take(2).toList(),
                plates: plates,
                shown: shown.clamp(0.0, plates.length + 2.0),
                vertical: compact,
              );
              // The field lies back under the card and settles flat as its
              // clip opens downward: transform and clip, no fade.
              return ClipRect(
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: .08 + .92 * open,
                  child: Transform(
                    alignment: Alignment.topCenter,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, .0012)
                      ..rotateX((1 - open) * 55 * math.pi / 180),
                    child: field,
                  ),
                ),
              );
            },
          ),
        ),
        Text(
          '“In 100” counts simulated games. “Typical” is the middle game. The board’s lines only mark where a number sits.',
          style: type.caption,
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: QAction(label: 'Open the game', onPressed: onOpen),
        ),
      ],
    );
  }
}

class _Plate {
  const _Plate(
    this.label,
    this.number,
    this.line,
    this.sub, {
    this.highlight = false,
    this.unit = 'in 100',
  });
  final String label, number, line, sub, unit;
  final bool highlight;
}

/// The field itself: turf and markings in one painter, the plates over it.
class _Field extends StatelessWidget {
  const _Field({
    required this.reading,
    required this.lean,
    required this.tdAway,
    required this.tdHome,
    required this.plates,
    required this.shown,
    required this.vertical,
  });
  final GameReading reading;
  final ReadingProp? lean;
  final List<ReadingProp> tdAway, tdHome;
  final List<_Plate> plates;

  /// How many plates have opened (fractional: the next is opening).
  final double shown;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final r = reading, type = context.qlType;
    final ink = QuantlayReadingColors.of(context);
    final scheme = context.qlScheme;
    final ground = QTeamIdentityScope.ground(context);
    final teams = QuantlayTeamColorTheme.of(context)
        .resolve([r.away, r.home], ground);
    Color team(String code) =>
        teams[QuantlayTeams.byCode(code)?.abbreviation]?.color ??
        scheme.outline;
    Widget open(int i, Widget child) {
      final t = (shown - i).clamp(0.0, 1.0);
      return Transform.scale(
        scale: .6 + .4 * t,
        child: t == 0 ? const SizedBox.shrink() : child,
      );
    }

    Widget plate(_Plate p) => DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: .9),
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(context.qlShapes.md),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: QColumn(
          crossAxisAlignment: CrossAxisAlignment.start,
          gap: QSpace.hair,
          children: [
            Text(p.label, style: type.kicker),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: p.number,
                    style: type.dataMedium.copyWith(
                      color: p.highlight
                          ? QuantlayLandingTokens.of(context).copper
                          : null,
                    ),
                  ),
                  TextSpan(text: ' ${p.unit}', style: type.caption),
                ],
              ),
            ),
            Text(p.line, style: type.label),
            Text(p.sub, style: type.caption),
          ],
        ),
      ),
    );
    Widget tdPlate(String team, List<ReadingProp> ps) => DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: .9),
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(context.qlShapes.md),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: 'TOP TD · ${teamName(r, team).toUpperCase()}   ',
                style: type.kicker,
              ),
              for (final p in ps) ...[
                TextSpan(text: '${p.lean.over} ', style: type.dataStrong),
                TextSpan(
                  text: '${p.player.name.split(' ').last}   ',
                  style: type.label,
                ),
              ],
            ],
          ),
        ),
      ),
    );
    final markings = RepaintBoundary(
      child: CustomPaint(
        painter: _FieldPainter(
          vertical: vertical,
          turf: Color.alphaBlend(
            ink.over.withValues(alpha: .06),
            scheme.surface,
          ),
          lines: scheme.onSurface.withValues(alpha: .16),
          homeZone: team(r.home).withValues(alpha: .35),
          awayZone: team(r.away).withValues(alpha: .35),
          laneFrom: lean == null ? null : (lean!.player.team == r.away),
          laneYards: lean?.range?.middle,
          lineYards: lean?.line,
          laneInk: ink.over,
          gapInk: ink.under,
          lineInk: ink.line,
        ),
      ),
    );
    // The end zones: the away side scores in the home end zone, the home
    // side in the away one.
    final awayTd = tdAway.isEmpty ? null : tdPlate(r.away, tdAway);
    final homeTd = tdHome.isEmpty ? null : tdPlate(r.home, tdHome);
    if (vertical) {
      return SizedBox(
        height: 760,
        child: Stack(
          children: [
            Positioned.fill(child: markings),
            if (awayTd != null)
              Positioned(top: 12, left: 16, right: 16, child: open(1, awayTd)),
            Positioned(
              top: 110,
              left: 16,
              right: 56,
              child: QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.snug,
                children: [
                  for (final (i, p) in plates.indexed) open(i, plate(p)),
                ],
              ),
            ),
            if (homeTd != null)
              Positioned(
                bottom: 12,
                left: 16,
                right: 16,
                child: open(2, homeTd),
              ),
          ],
        ),
      );
    }
    return AspectRatio(
      aspectRatio: 1200 / 533,
      child: Stack(
        children: [
          Positioned.fill(child: markings),
          if (homeTd != null)
            Positioned(left: 8, top: 12, width: 220, child: open(2, homeTd)),
          if (awayTd != null)
            Positioned(right: 8, top: 12, width: 220, child: open(1, awayTd)),
          Positioned(
            left: 110,
            right: 110,
            top: 64,
            child: Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final (i, p) in plates.indexed)
                  SizedBox(width: 250, child: open(i, plate(p))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Turf, yard lines, the two end zones in their teams' ink, and the one
/// number drawn to scale: the biggest lean's typical yards along its lane
/// from his own goal line, the book's line across the field, the gap
/// between them.
class _FieldPainter extends CustomPainter {
  _FieldPainter({
    required this.vertical,
    required this.turf,
    required this.lines,
    required this.homeZone,
    required this.awayZone,
    required this.laneFrom,
    required this.laneYards,
    required this.lineYards,
    required this.laneInk,
    required this.gapInk,
    required this.lineInk,
  });
  final bool vertical;
  final Color turf, lines, homeZone, awayZone, laneInk, gapInk, lineInk;

  /// Whether the lane runs from the away side's goal line (true), the
  /// home side's (false), or there is none (null).
  final bool? laneFrom;
  final double? laneYards, lineYards;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(18),
    );
    canvas.save();
    canvas.clipRRect(rrect);
    canvas.drawRect(Offset.zero & size, Paint()..color = turf);
    // Along the field: 120 yards, 10 in each end zone.
    final length = vertical ? size.height : size.width;
    final yard = length / 120;
    Rect band(double from, double to) => vertical
        ? Rect.fromLTRB(0, from * yard, size.width, to * yard)
        : Rect.fromLTRB(from * yard, 0, to * yard, size.height);
    // Vertical: the away side scores at the top (the home end zone there).
    canvas.drawRect(
      band(0, 10),
      Paint()..color = vertical ? homeZone : homeZone,
    );
    canvas.drawRect(band(110, 120), Paint()..color = awayZone);
    final ink = Paint()..color = lines;
    for (var yd = 10; yd <= 110; yd += 5) {
      final at = yd * yard;
      final w = yd % 10 == 0 ? 1.5 : .8;
      if (vertical) {
        canvas.drawRect(Rect.fromLTWH(0, at - w / 2, size.width, w), ink);
      } else {
        canvas.drawRect(Rect.fromLTWH(at - w / 2, 0, w, size.height), ink);
      }
    }
    // The lane: from the leaning player's own goal line toward the other.
    final from = laneFrom;
    if (from != null && laneYards != null && lineYards != null) {
      // Away players start at the far goal line (110) and gain toward 10.
      double pos(double yards) => from ? 110 - yards : 10 + yards;
      final laneAt = vertical ? size.width - 28 : size.height - 22;
      Rect lane(double a, double b) {
        final lo = math.min(pos(a), pos(b)) * yard,
            hi = math.max(pos(a), pos(b)) * yard;
        return vertical
            ? Rect.fromLTRB(laneAt, lo, laneAt + 10, hi)
            : Rect.fromLTRB(lo, laneAt, hi, laneAt + 10);
      }

      final typical = laneYards!.clamp(0.0, 100.0),
          line = lineYards!.clamp(0.0, 100.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(lane(0, typical), const Radius.circular(4)),
        Paint()..color = laneInk,
      );
      if (line > typical) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            lane(typical, line),
            const Radius.circular(3),
          ),
          Paint()
            ..color = gapInk
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2,
        );
      }
      final l = pos(line) * yard;
      canvas.drawRect(
        vertical
            ? Rect.fromLTWH(0, l - 1.25, size.width, 2.5)
            : Rect.fromLTWH(l - 1.25, 0, 2.5, size.height),
        Paint()..color = lineInk,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FieldPainter old) =>
      old.vertical != vertical ||
      old.turf != turf ||
      old.lines != lines ||
      old.homeZone != homeZone ||
      old.awayZone != awayZone ||
      old.laneFrom != laneFrom ||
      old.laneYards != laneYards ||
      old.lineYards != lineYards ||
      old.laneInk != laneInk ||
      old.gapInk != gapInk ||
      old.lineInk != lineInk;
}
