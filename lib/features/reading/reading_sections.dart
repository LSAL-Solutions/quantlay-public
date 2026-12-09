import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/compact_layout.dart' show QCompact;
import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/surface.dart';
import '../../widgets/team_split_bar.dart' show TeamSplitBar;
import 'game_reading.dart';
import 'player_avatar.dart';
import 'reading_charts.dart';
import 'reading_marks.dart';

/// A section of a reading page: a kicker, an optional title and a trailing
/// link, over its content.
/// A reading card: the sheet with the site's card inset
/// (`cardPadding`, as `QCompactCard` and `QChartCard` pad theirs). A card
/// placed inside a card becomes a well through [QSurface], and a well takes
/// the tighter control inset.
class ReadingCard extends StatelessWidget {
  const ReadingCard({
    super.key,
    required this.child,
    this.role = QSurfaceRole.sheet,
  });
  final Widget child;
  final QSurfaceRole role;
  @override
  Widget build(BuildContext context) {
    final actual = QSurface.resolve(context, role);
    return QSurface(
      role: role,
      padding: actual == QSurfaceRole.well
          ? context.qlSpacing.controlPadding
          : context.qlSpacing.cardPadding,
      child: child,
    );
  }
}

/// Rows on a [ReadingCard], or bare where another card holds them.
class _Carded extends StatelessWidget {
  const _Carded({required this.card, required this.child});
  final bool card;
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      card ? ReadingCard(child: child) : child;
}

class ReadingSection extends StatelessWidget {
  const ReadingSection({
    super.key,
    required this.kicker,
    required this.child,
    this.title,
    this.trailing,
    this.note,
  });
  final String kicker;
  final String? title, note;
  final Widget? trailing;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    // Wider, sections stand side by side in rows: each header's first line is
    // a link's height whatever it holds, the kicker and what trails it centred
    // on it, so the kickers of a row line up, link or none (owner 2026-10-22:
    // "look at the overall layout and improve it"). On a phone, as compact as
    // its content.
    final line = QCompact.of(context) ? null : kMinInteractiveDimension;
    final kickerLine = MediaQuery.textScalerOf(context).scale(type.kicker.fontSize ?? 12) *
        (type.kicker.height ?? 1.2);
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [
        Row(
          crossAxisAlignment: line == null ? CrossAxisAlignment.center : CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: EdgeInsets.only(top: line == null ? 0 : math.max(0, (line - kickerLine) / 2)),
                child: QColumn(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  gap: QSpace.hair,
                  children: [
                    Semantics(
                      header: title == null,
                      child: Text(kicker, style: type.kicker),
                    ),
                    if (title case final t?)
                      Semantics(
                        header: true,
                        child: Text(t, style: type.headline),
                      ),
                    if (note case final n?) Text(n, style: type.caption),
                  ],
                ),
              ),
            ),
            if (trailing case final t?)
              line == null
                  ? t
                  : ConstrainedBox(
                      constraints: BoxConstraints(minHeight: line),
                      child: Align(alignment: Alignment.centerRight, widthFactor: 1, child: t),
                    ),
          ],
        ),
        child,
      ],
    );
  }
}

/// A team's name from the reading, or its code.
String teamName(GameReading r, String code) => r.teams[code]?.name ?? code;

/// Who the sims favour, in words: never without the number beside it.
String winWords(GameReading r) {
  final away = r.game.win[r.away], home = r.game.win[r.home];
  if (away == null || home == null) return 'Unavailable';
  final lead = away >= home ? r.away : r.home;
  final p = math.max(away, home);
  final name = teamName(r, lead);
  if (p < 53) return 'A coin flip';
  if (p < 60) return '$name, barely';
  if (p < 70) return '$name, likely';
  return '$name, clearly';
}

String _fmt(double? v) =>
    v == null ? '—' : v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// Who wins: the words, the number, the split, the typical score and the
/// total's range, then the one sentence.
/// The win chance as it first arrives: from an even split, the bar grows
/// and the number counts up to tonight's chance, once per game per session
/// (600 ms, emphasized decelerate). Afterwards, and under reduced motion, it
/// stands. [builder]'s `t` runs 0 (even) → 1 (tonight).
class WinCountUp extends StatefulWidget {
  const WinCountUp({super.key, required this.gameId, required this.builder});
  final String gameId;
  final Widget Function(BuildContext context, double t) builder;

  static final _shown = <String>{};

  /// A chance as it stands at [t]: from the even split to [value].
  static double at(num value, double t, {num even = 50}) =>
      even + (value - even) * t;

  @override
  State<WinCountUp> createState() => _WinCountUpState();
}

class _WinCountUpState extends State<WinCountUp> {
  bool? animate;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    animate ??=
        !MediaQuery.disableAnimationsOf(context) &&
        WinCountUp._shown.add(widget.gameId);
  }

  @override
  Widget build(BuildContext context) => animate!
      ? TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 600),
          curve: Easing.emphasizedDecelerate,
          builder: (context, t, _) => widget.builder(context, t),
        )
      : widget.builder(context, 1);
}

class WhoWins extends StatelessWidget {
  const WhoWins({super.key, required this.reading, this.dense = false});
  final GameReading reading;
  final bool dense;
  @override
  Widget build(BuildContext context) {
    final r = reading, g = r.game, type = context.qlType;
    final away = g.win[r.away], home = g.win[r.home];
    final lead = away == null || home == null ? null : away >= home ? r.away : r.home;
    final total = g.total;
    final score = g.scoreMiddle;
    final bars = QuantlayBarTokens.of(context);
    return ReadingCard(
      role: QSurfaceRole.sheet,
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          Text('Who wins', style: type.kicker),
          if (away != null && home != null) WinCountUp(
            gameId: '${r.gameId}|${r.forecastDigest}|${r.horizon}',
            builder: (context, t) => QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.snug,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(child: Text(winWords(r), style: type.headline)),
                    InHundred(
                      WinCountUp.at(math.max(away, home), t).round(),
                      style: dense ? type.dataMedium : type.dataLarge,
                      unit: r.isMarginal ? '/100' : 'in 100 sims',
                    ),
                  ],
                ),
                // One soft pill in the two teams' own colours (owner
                // 2026-10-05: "Chiefs 59 · 41 Raiders"), the page's own
                // where it sets them.
                TeamSplitBar(
                  away: WinCountUp.at(away, t),
                  home: WinCountUp.at(home, t),
                  tie: (g.tie ?? 0) * t,
                  awayColor: bars.teamBar(
                    r.away,
                    TeamSplitBar.colors(r.away, r.home).$1,
                  ),
                  homeColor: bars.teamBar(
                    r.home,
                    TeamSplitBar.colors(r.away, r.home).$2,
                  ),
                ),
              ],
            ),
          ),
          if (away == null || home == null)
            Text('Unavailable', style: type.headline),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${teamName(r, r.away)} ${away ?? '—'}',
                  style: (lead == r.away ? type.label : type.body),
                ),
              ),
              Text(
                '${home ?? '—'} ${teamName(r, r.home)}',
                style: (lead == r.home ? type.label : type.body),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: context.qlSpacing.horizontal(QSpace.base),
            children: [
              Expanded(
                child: _Stat(
                  label: 'Likely score',
                  value: '${_fmt(score[r.away])}–${_fmt(score[r.home])}',
                  note: '${r.away} first · ${r.isMarginal ? 'middle' : 'the middle of the sims'}',
                ),
              ),
              Expanded(
                child: _Stat(
                  label: 'Total points',
                  value: _fmt(total?.middle),
                  note: total == null ? 'Unavailable' :
                      '${r.isMarginal ? 'Middle half' : 'Most sims land'} ${_fmt(total.likely[0])}–${_fmt(total.likely[1])}',
                ),
              ),
            ],
          ),
          if (g.shortVersion case final s? when !dense)
            Text(s, style: type.bodyLarge),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, required this.note});
  final String label, value, note;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.start,
      gap: QSpace.hair,
      children: [
        Text(label, style: type.kicker),
        ReadingFigure(value, style: type.dataMedium),
        Text(note, style: type.caption),
      ],
    );
  }
}

/// A meter for one layer's edge: the centre is even; a soft pill runs out
/// toward the side the layer favours, as far as it leans (owner
/// 2026-10-05, the board's "Where the edge is, layer by layer"). [color]
/// is that side's: the game's leader in teal, the other in mineral.
class EdgeMeter extends StatelessWidget {
  const EdgeMeter({
    super.key,
    required this.towardAway,
    required this.strength,
    this.color,
    this.index = 0,
  });
  final bool? towardAway;
  final double strength;
  final Color? color;

  /// Its row in a list: the bars run out in turn, 60 ms apart.
  final int index;
  @override
  Widget build(BuildContext context) {
    final ink = QuantlayReadingColors.of(context);
    final bars = QuantlayBarTokens.of(context);
    final delay = 60.0 * index;
    return SizedBox(
      height: bars.pill + 4,
      child: RepaintBoundary(
        // The pill runs out from the centre to its side (450 ms, emphasized
        // decelerate); under reduced motion it stands in place.
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: strength),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : Duration(milliseconds: 450 + delay.round()),
          curve: Interval(
            delay / (450 + delay),
            1,
            curve: Easing.emphasizedDecelerate,
          ),
          builder: (context, reach, _) => CustomPaint(
            painter: _EdgePainter(
              towardAway: towardAway,
              strength: reach,
              thickness: bars.pill,
              track: bars.track,
              tick: ink.dotRest,
              fill: towardAway == null ? ink.close : (color ?? bars.lead),
            ),
          ),
        ),
      ),
    );
  }
}

class _EdgePainter extends CustomPainter {
  _EdgePainter({
    required this.towardAway,
    required this.strength,
    required this.track,
    required this.tick,
    required this.fill,
    required this.thickness,
  });
  final bool? towardAway;
  final double strength, thickness;
  final Color track, tick, fill;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2, mid = size.width / 2;
    final half = thickness / 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, cy - half, size.width, thickness),
        Radius.circular(half),
      ),
      Paint()..color = track,
    );
    final reach = (mid - 2) * strength.clamp(0.0, 1.0);
    if (towardAway == null) {
      canvas.drawCircle(Offset(mid, cy), half - 1, Paint()..color = fill);
    } else if (reach > .5) {
      final round = Radius.circular(math.min(half, reach));
      final rect = towardAway!
          ? Rect.fromLTRB(mid - reach, cy - half, mid, cy + half)
          : Rect.fromLTRB(mid, cy - half, mid + reach, cy + half);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          rect,
          topLeft: towardAway! ? round : Radius.zero,
          bottomLeft: towardAway! ? round : Radius.zero,
          topRight: towardAway! ? Radius.zero : round,
          bottomRight: towardAway! ? Radius.zero : round,
        ),
        Paint()..color = fill,
      );
    }
    // Even: a soft rule through the middle.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(mid - 1, cy - half - 3, 2, thickness + 6),
        const Radius.circular(1),
      ),
      Paint()..color = tick,
    );
  }

  @override
  bool shouldRepaint(_EdgePainter old) =>
      old.towardAway != towardAway ||
      old.strength != strength ||
      old.track != track ||
      old.tick != tick ||
      old.fill != fill ||
      old.thickness != thickness;
}

/// Where the edge is: the layers that count most, biggest first (owner
/// 2026-10-05, the board's card): one row each, its name, a soft bar from
/// the centre toward the side it favours (the game's leader in teal, the
/// other in mineral), and that side with how much it matters. A row opens
/// its sentence.
class EdgeList extends StatelessWidget {
  const EdgeList({
    super.key,
    required this.reading,
    this.limit = 5,
    this.card = true,
  });
  final GameReading reading;
  final int limit;

  /// On a card of its own; false where it stands inside another's (the
  /// week's quick look, whose toggle shares the card).
  final bool card;

  static bool strong(ReadingEdge e) =>
      e.matters == 'A lot' || e.matters == 'Most with backups';

  @override
  Widget build(BuildContext context) {
    final r = reading;
    final shown = r.game.edges.where(strong).take(limit).toList();
    final bars = QuantlayBarTokens.of(context);
    if (shown.isEmpty) {
      return Text(r.isMarginal ? 'Not available for this forecast.' : 'No layer leans hard either way tonight.',
          style: context.qlType.body);
    }
    final leader = (r.game.win[r.away] ?? -1) > (r.game.win[r.home] ?? -1) ? r.away : r.home;
    return _Carded(
      card: card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, e) in shown.indexed) ...[
            if (i > 0) const Divider(),
            _EdgeRow(
              key: ValueKey('edge-row-${e.key}'),
              reading: r,
              edge: e,
              index: i,
              color: bars.teamBar(e.side, bars.forSide(e.side, leader)),
            ),
          ],
        ],
      ),
    );
  }
}

class _EdgeRow extends StatefulWidget {
  const _EdgeRow({
    super.key,
    required this.reading,
    required this.edge,
    required this.index,
    required this.color,
  });
  final GameReading reading;
  final ReadingEdge edge;
  final int index;
  final Color color;
  @override
  State<_EdgeRow> createState() => _EdgeRowState();
}

class _EdgeRowState extends State<_EdgeRow> {
  bool open = false;
  @override
  Widget build(BuildContext context) {
    final r = widget.reading, e = widget.edge, type = context.qlType;
    final quiet = context.qlScheme.onSurfaceVariant;
    final side = e.neutral ? 'EVEN' : e.side;
    final still = MediaQuery.disableAnimationsOf(context);
    final sentence = Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(e.text, style: type.body.copyWith(color: quiet)),
    );
    return Semantics(
      container: true,
      button: true,
      expanded: open,
      label:
          '${e.name}, matters ${e.matters.toLowerCase()}: ${e.neutral ? 'even' : 'favours ${teamName(r, e.side)}'}. ${e.text}',
      excludeSemantics: true,
      child: InkWell(
        onTap: () => setState(() => open = !open),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                spacing: 12,
                children: [
                  Expanded(flex: 11, child: Text(e.name, style: type.body)),
                  Expanded(
                    flex: 10,
                    child: EdgeMeter(
                      towardAway: e.neutral ? null : e.side == r.away,
                      strength: e.strength,
                      color: widget.color,
                      index: widget.index,
                    ),
                  ),
                  SizedBox(
                    width: 84,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(side, style: type.dataStrong),
                        Text(
                          e.matters == 'Most with backups'
                              ? 'with backups'
                              : e.matters.toLowerCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type.caption.copyWith(color: quiet),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (still)
              open ? sentence : const SizedBox.shrink()
            else
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Easing.emphasizedDecelerate,
                alignment: Alignment.topCenter,
                child: open ? sentence : const SizedBox(width: double.infinity),
              ),
          ],
        ),
      ),
    );
  }
}

/// Everything else the model weighs (owner 2026-10-05, "easier to read"):
/// a card of rows, each its name with the side it leans to on the same line
/// (the game's leader in teal, the other in mineral; even, no edge or
/// waiting in the quiet ink), and its sentence beneath.
class AlsoInTheModel extends StatelessWidget {
  const AlsoInTheModel({super.key, required this.reading});
  final GameReading reading;
  @override
  Widget build(BuildContext context) {
    final r = reading, type = context.qlType;
    final quiet = context.qlScheme.onSurfaceVariant;
    final rest = r.game.edges.where((e) => !EdgeList.strong(e)).toList();
    if (rest.isEmpty) return const SizedBox.shrink();
    final leader = r.game.win[r.away]! > r.game.win[r.home]! ? r.away : r.home;
    final bars = QuantlayBarTokens.of(context);
    (String, Color) tag(ReadingEdge e) => switch (e.side) {
      'even' => ('Even', bars.neutral),
      'none' => ('No edge', bars.neutral),
      'waiting' => ('Waiting for data', bars.neutral),
      final side => (teamName(r, side), bars.forSide(side, leader)),
    };
    return ReadingCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, e) in rest.indexed) ...[
            if (i > 0)
              const Divider(),
            Builder(
              builder: (context) {
                final (words, ink) = tag(e);
                return Semantics(
                  container: true,
                  label: '${e.name}: ${words.toLowerCase()}. ${e.text}',
                  excludeSemantics: true,
                  child: Padding(
                    key: ValueKey('also-row-${e.key}'),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 4,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          spacing: 12,
                          children: [
                            Expanded(child: Text(e.name, style: type.label)),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              spacing: 6,
                              children: [
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: ink,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const SizedBox.square(dimension: 8),
                                ),
                                Text(
                                  words,
                                  style: type.label.copyWith(
                                    fontSize: 14,
                                    color: ink,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        Text(
                          e.text,
                          style: type.body.copyWith(
                            color: quiet,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// What swings tonight's win chance in the sims: how often each moment
/// happens and the leading side's chance when it does.
class TippingPoints extends StatelessWidget {
  const TippingPoints({
    super.key,
    required this.reading,
    this.onOpen,
    this.card = true,
  });
  final GameReading reading;
  final ValueChanged<ReadingTipping>? onOpen;

  /// On a card of its own; false where it stands inside another's.
  final bool card;

  /// The rows, the biggest swing from the leader's count first.
  static List<ReadingTipping> rows(GameReading r) {
    final g = r.game;
    if (g.tipping.isEmpty || g.win[r.away] == null || g.win[r.home] == null) return const [];
    final lead = g.win[r.away]! >= g.win[r.home]! ? r.away : r.home;
    final now = g.win[lead]!;
    return [...g.tipping]..sort(
        (a, b) =>
            (b.win[lead]! - now).abs().compareTo((a.win[lead]! - now).abs()),
      );
  }

  /// One tipping point (owner 2026-10-05, the board's card): what happens,
  /// the side it favours with that side's win count in it, and the bar of
  /// that count, the game's leader in teal and the other in mineral.
  @override
  Widget build(BuildContext context) {
    final r = reading, g = r.game, type = context.qlType;
    final list = rows(r);
    if (list.isEmpty) {
      return r.isMarginal
          ? Text('Not available for this forecast.', style: type.body)
          : const SizedBox.shrink();
    }
    final lead = g.win[r.away]! >= g.win[r.home]! ? r.away : r.home;
    final bars = QuantlayBarTokens.of(context);
    return _Carded(
      card: card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, t) in list.indexed) ...[
            if (i > 0) const Divider(),
            Builder(
              builder: (context) {
                // The side this happening favours, and its count in it.
                final side = t.win[r.away]! > t.win[r.home]! ? r.away : r.home;
                final win = t.win[side]!;
                return Semantics(
                  container: true,
                  button: onOpen != null,
                  label:
                      '${t.label}: ${teamName(r, side)} win $win in 100, in ${t.share} of 100 sims',
                  excludeSemantics: true,
                  child: InkWell(
                    key: ValueKey('tipping-row-${t.key}'),
                    onTap: onOpen == null ? null : () => onOpen!(t),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 10,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            spacing: 12,
                            children: [
                              Expanded(child: Text(t.label, style: type.body)),
                              ReadingFigure(
                                '$side $win',
                                style: type.dataStrong,
                              ),
                            ],
                          ),
                          ReadingBar(
                            value: win / 100,
                            height: bars.bar,
                            color: bars.teamBar(side, bars.forSide(side, lead)),
                            track: bars.track,
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

/// Thresholds found in 2023–24 games and where tonight's teams sit: a
/// watch list, never folded into tonight's numbers.
class WatchList extends StatelessWidget {
  const WatchList({super.key, required this.reading});
  final GameReading reading;
  @override
  Widget build(BuildContext context) {
    final r = reading, type = context.qlType;
    final ink = QuantlayReadingColors.of(context);
    final byKey = <String, List<(String, ReadingWatch)>>{};
    for (final team in [r.away, r.home]) {
      for (final w in r.teams[team]?.watch ?? const <ReadingWatch>[]) {
        byKey.putIfAbsent(w.key, () => []).add((team, w));
      }
    }
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.base,
      children: [
        Text(
          'Thresholds found in 2023–24 games, and where these teams sit. Not in tonight’s numbers.',
          style: type.caption,
        ),
        for (final rows in byKey.values)
          QColumn(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            gap: QSpace.hair,
            children: [
              Text(rows.first.$2.name, style: type.label),
              Text(
                '${rows.map((x) => '${x.$1} ${_fmt(x.$2.value)}').join(' · ')} ${rows.first.$2.unit} · line ${_fmt(rows.first.$2.threshold)}',
                style: type.body,
              ),
              // The track is the first team's rate: its colour.
              QuantlayTeamBars(
                team: rows.first.$1,
                child: RateTrack(
                  label: rows.first.$2.unit,
                  tonight: rows.first.$2.value,
                  league: rows.first.$2.threshold,
                  unit: rows.first.$2.unit,
                ),
              ),
              if (rows.any((x) => x.$2.past))
                Text(
                  '${rows.where((x) => x.$2.past).map((x) => teamName(r, x.$1)).join(' and ')} past the line.',
                  style: type.caption.copyWith(color: ink.close),
                ),
            ],
          ),
      ],
    );
  }
}

/// The halftime scripts, one row each: how often, and who wins from there.
class ScriptRows extends StatelessWidget {
  const ScriptRows({super.key, required this.reading, this.onOpen});
  final GameReading reading;
  final VoidCallback? onOpen;
  @override
  Widget build(BuildContext context) {
    final r = reading, type = context.qlType;
    String name(ReadingScript s) => switch (s.key) {
      'away_lead_half' => '${teamName(r, r.away)} control',
      'home_lead_half' => '${teamName(r, r.home)} control',
      _ => 'Tight at half',
    };
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.tight,
      children: [
        for (final s in r.game.scripts)
          InkWell(
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(child: Text(name(s), style: type.label)),
                  Text('${s.share} in 100', style: type.caption),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// One prop, as the list shows it: who, what and the line; the lean; the
/// twenty dots; his last games against the line; one reason.
class PropCard extends StatelessWidget {
  const PropCard({
    super.key,
    required this.prop,
    required this.onOpen,
    this.selected = false,
    this.result,
  });
  final ReadingProp prop;
  final VoidCallback onOpen;
  final bool selected;

  /// How the prop settled, once the game is final (the page builds it:
  /// `SettledResult`); beneath the lean.
  final Widget? result;

  /// The card's width from which the lean stands beside the words.
  static const besideFrom = 340.0;
  @override
  Widget build(BuildContext context) {
    final p = prop, type = context.qlType;
    final past = p.past;
    return Semantics(
      button: true,
      selected: selected,
      child: QSurface(
        role: QSurfaceRole.sheet,
        padding: EdgeInsets.zero,
        child: InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(
            QuantlaySurfaces.of(context).radius(QSurfaceRole.sheet),
          ),
          child: Padding(
            padding: context.qlSpacing.cardPadding,
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.tight,
              children: [
                // M3's list item: the 40 dp avatar, 16 dp to the words.
                // In a narrow column (the wide Overview's props) the lean
                // steps under the words, so a name never breaks mid-word.
                LayoutBuilder(
                  builder: (context, box) {
                    final list = QuantlayListTheme.of(context);
                    final words = Expanded(
                      child: QColumn(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        gap: QSpace.hair,
                        children: [
                          Text(p.player.name, style: type.label),
                          Text(
                            [
                              [p.player.team, ?p.player.position].join(' '),
                              p.words,
                              if (p.line != null && !p.binary) 'line ${_fmt(p.line)}',
                            ].join(' · '),
                            style: type.caption,
                          ),
                        ],
                      ),
                    );
                    final avatar = PlayerAvatar(
                      player: p.player,
                      size: list.avatar,
                    );
                    // The lean is the badge the old card wore (owner
                    // 2026-10-15: "this is not what the card looked like
                    // before"): its side and its words with the count, for
                    // whichever engine read the prop. A lean with no words
                    // (an old marginal file) reads as its count.
                    final Widget lean = p.lean != null && p.lean!.words.isNotEmpty
                        ? LeanMark(p.lean!, dense: true)
                        : p.lean != null
                        ? InHundred(p.lean!.per100, unit: '/100')
                        : p.per100 != null
                        ? InHundred(p.per100!, unit: '/100')
                        : ReadingFigure(_fmt(p.range?.middle));
                    if (box.maxWidth >= PropCard.besideFrom) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: list.gap,
                        children: [avatar, words, lean],
                      );
                    }
                    return QColumn(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      gap: QSpace.tight,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: list.gap,
                          children: [avatar, words],
                        ),
                        Padding(
                          padding: EdgeInsetsDirectional.only(
                            start: list.avatar + list.gap,
                          ),
                          child: lean,
                        ),
                      ],
                    );
                  },
                ),
                ?result,
                // The twenty dots, as the old card drew them; a prop with no
                // lean (no line to lean on) keeps its likely range instead.
                if (!p.binary && p.lean != null) DotStrip(under: p.lean!.under, size: 10, gap: 3),
                if (p.lean == null && p.range != null) Text(
                  '${_fmt(p.range!.likely[0])}–${_fmt(p.range!.likely[1])}',
                  style: type.caption,
                ),
                if (past != null && past.window > 0 && !p.binary && p.lean != null)
                  Text(
                    'Last ${past.window}: ${past.over} over · tonight’s sims: ${p.lean!.over} in 100',
                    style: type.caption,
                  ),
                if (p.tag case final tag?)
                  Text(
                    tag[0].toUpperCase() + tag.substring(1),
                    style: type.caption,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One side of the game: its offence against the other's defence.
class TeamPanel extends StatelessWidget {
  const TeamPanel({super.key, required this.team, required this.reading});
  final ReadingTeam team;
  final GameReading reading;
  @override
  Widget build(BuildContext context) {
    final t = team, type = context.qlType;
    final rates = t.rates;
    final staff = t.staff;
    final d = t.opponentDefense;
    return ReadingCard(
      role: QSurfaceRole.sheet,
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          Text(
            '${t.name} offense · vs ${teamName(reading, t.vs)} defense',
            style: type.kicker,
          ),
          Row(
            spacing: context.qlSpacing.horizontal(QSpace.base),
            children: [
              Expanded(
                child: _Stat(
                  label: 'Points',
                  value: _fmt(t.points?.middle),
                  note: t.points == null ? 'Unavailable' :
                      '${reading.isMarginal ? 'Middle half' : 'Most sims'} ${_fmt(t.points!.likely[0])}–${_fmt(t.points!.likely[1])}',
                ),
              ),
              Expanded(
                child: _Stat(
                  label: 'Touchdowns',
                  value: _fmt(t.touchdowns?.middle),
                  note: t.touchdowns == null ? 'Unavailable' :
                      '${reading.isMarginal ? 'Middle half' : 'Most sims'} ${_fmt(t.touchdowns!.likely[0])}–${_fmt(t.touchdowns!.likely[1])}',
                ),
              ),
            ],
          ),
          Text(
            'About ${_fmt(t.plays)} plays, passes on ${t.passPer100 ?? '—'} of 100 · '
            '${_fmt(t.carries)} carries, ${_fmt(t.targets)} targets',
            style: type.body,
          ),
          if (rates['tdPer100Drives'] case final x?)
            RateTrack(
              label: 'Touchdowns per 100 drives',
              tonight: x.tonight,
              league: x.league,
              unit: 'per 100 drives',
            ),
          if (rates['bigPlaysPer100'] case final x?)
            RateTrack(
              label: '20+ yard plays per 100 plays',
              tonight: x.tonight,
              league: x.league,
              unit: 'per 100 plays',
            ),
          if (rates['sacksPer100'] case final x?)
            RateTrack(
              label: 'Sacks taken per 100 plays',
              tonight: x.tonight,
              league: x.league,
              unit: 'per 100 plays',
              higherIsBetter: false,
            ),
          if (rates['intsPer100'] case final x?)
            RateTrack(
              label: 'Interceptions per 100 plays',
              tonight: x.tonight,
              league: x.league,
              unit: 'per 100 plays',
              higherIsBetter: false,
            ),
          if (rates['fumblesPer100'] case final x?)
            RateTrack(
              label: 'Lost fumbles per 100 plays',
              tonight: x.tonight,
              league: x.league,
              unit: 'per 100 plays',
              higherIsBetter: false,
            ),
          if (d != null)
            Text(
              'The ${teamName(reading, t.vs)} defense this season (${d.games} games): '
              '${_fmt(d.rush)} rush yards a game (${_ordinal(d.rushRank)} of 32), '
              '${_fmt(d.pass)} pass yards (${_ordinal(d.passRank)}).',
              style: type.body,
            ),
          if (t.quarterback case final q?)
            Text(
              q.touchdownRate < .97
                  ? '${q.starter} starts: touchdown chances drop about ${((1 - q.touchdownRate) * 100).round()}%.'
                  : '${q.starter} starts, at his usual level.',
              style: type.body,
            ),
          // The evidence below names who calls each side (the play-caller
          // table); the staff line stands only without it.
          if (staff != null && t.evidence == null)
            Text(
              [
                if (staff.headCoach case final hc?) 'Head coach $hc',
                if (staff.offense case final oc? when oc != staff.headCoach)
                  'play-caller $oc',
                if (staff.defense case final dc?) 'defense $dc',
              ].join(' · '),
              style: type.caption,
            ),
        ],
      ),
    );
  }
}

String _ordinal(int n) {
  final teen = n % 100 >= 11 && n % 100 <= 13;
  final suffix = teen
      ? 'th'
      : switch (n % 10) {
          1 => 'st',
          2 => 'nd',
          3 => 'rd',
          _ => 'th',
        };
  return '$n$suffix';
}

/// A share drawn as a bar: data, not progress, so it carries no progress
/// semantics; the number beside it is what is read.
class ReadingBar extends StatelessWidget {
  const ReadingBar({
    super.key,
    required this.value,
    required this.color,
    this.height = 6,
    this.track,
  });
  final double value;
  final Color color;
  final double height;

  /// The bar's ground; the card's high surface without one.
  final Color? track;

  /// The bar grows from zero on its first view and moves to a new value
  /// (400 ms, emphasized decelerate); under reduced motion it stands.
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: height,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: track ?? context.qlScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(height / 2),
        ),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: value.clamp(0.0, 1.0)),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 400),
          curve: Easing.emphasizedDecelerate,
          builder: (context, grown, _) => Align(
            alignment: AlignmentDirectional.centerStart,
            child: FractionallySizedBox(
              widthFactor: grown,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(height / 2),
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
