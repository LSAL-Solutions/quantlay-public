import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import 'game_reading.dart';
import 'reading_sections.dart';
import 'throw_clock.dart';

/// His clock (owner 2026-09-30: "a qb time to throw hyper volume … his
/// pass distribution under diff time to throw layers and qb rating, pass
/// completion and interception likelihood under each; overlap that with
/// qb past hc and or dc meetings not team"; then "a chart that shows where
/// the matchup places the anticipated throw region … passing yards mean
/// for each time to throw and receiving distribution for each level").
/// History, never mixed with the sims.
class ThrowClockView extends StatelessWidget {
  const ThrowClockView({super.key, required this.clock, required this.reading});
  final ThrowClock clock;
  final GameReading reading;

  @override
  Widget build(BuildContext context) {
    final u = clock.usual, r = clock.region;
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.roomy,
      children: [
        if (u != null)
          ReadingSection(
            kicker: 'How long he holds it',
            note:
                'Seconds from snap to throw, ${u.since}–${u.until}, read against '
                'each season’s league (the clock is charted a season late). '
                'Sacks and scrambles never get a throw, so they have no clock.',
            child: ReadingCard(
              child: QColumn(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                gap: QSpace.base,
                children: [
                  _Summary(usual: u),
                  if (r != null) ...[
                    ThrowRegionChart(region: r),
                    _RegionLegend(region: r),
                  ],
                  const _StackLegend(),
                  for (final (i, l) in u.layers.indexed)
                    _LayerRow(
                      layer: l,
                      tonight: r != null && i < r.tonightLayers.length
                          ? r.tonightLayers[i]
                          : null,
                      most: u.layers.fold<int>(
                        1,
                        (a, x) => math.max(a, math.max(x.per100, x.base ?? 0)),
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (clock.receivers.isNotEmpty)
          ReadingSection(
            kicker: 'His receivers by the clock',
            note:
                'Of each receiver’s targets from any passer since he came into '
                'the league, how many came in each layer, and his yards a '
                'target there.',
            child: ReadingCard(
              child: _ReceiverTable(receivers: clock.receivers),
            ),
          ),
        for (final c in clock.coaches)
          ReadingSection(
            kicker: 'Against ${c.name}',
            note:
                '${teamName(reading, c.team)} ${_role(c.role)}. His games '
                'against him on any team, and every passer against his '
                '${c.role == 'hc' ? 'teams' : 'defenses'}, each against '
                'their own usual clock.',
            child: ReadingCard(child: _CoachBlock(coach: c)),
          ),
      ],
    );
  }
}

String _role(String role) => switch (role) {
  'dc' => 'defensive play-caller',
  'hc' => 'head coach',
  _ => 'head coach and defensive play-caller',
};

String _sec(double v) => v.toStringAsFixed(2);
String _one(double v) => v.toStringAsFixed(1);
String _signed(double v) => '${v >= 0 ? '+' : '−'}${_one(v.abs())}';

/// Seconds later or sooner than a usual, in words.
String _later(double v) => v.abs() < .005
    ? 'on his usual clock'
    : '${_sec(v.abs())} seconds ${v > 0 ? 'later' : 'sooner'} than usual';

class _Summary extends StatelessWidget {
  const _Summary({required this.usual});
  final ClockUsual usual;
  @override
  Widget build(BuildContext context) {
    final u = usual, type = context.qlType;
    final lines = [
      if (u.medianSeconds case final m?)
        'Half his throws are out by ${_sec(m)} seconds '
            '(league ${_sec(u.leagueSeconds ?? 2.5)}). ${u.quick} of 100 leave '
            'before 2.5 seconds (league ${u.leagueQuick}).',
      if (u.volume case final v?)
        'His throws cover ${_one(v)} times the league’s region of seconds, '
            'depth and side'
            '${(u.deeperWhenHeld ?? 0) >= .2 ? ', and the longer he holds it the deeper it goes' : ''}.',
      '${u.sacks} sacks and ${u.scrambles} scrambles in ${u.dropbacks} '
          'dropbacks never got a throw.',
    ];
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.hair,
      children: [for (final l in lines) Text(l, style: type.body)],
    );
  }
}

// ---------------------------------------------------------------- the region
/// Where his throws land: seconds from snap to throw across, air yards up.
/// His usual region is outlined (the inner line holds half his throws, the
/// outer four fifths); tonight's is filled: his usual reweighted by what
/// tonight's defensive play-caller did to every passer and by his own games
/// against him. Those games' throws are dots. The layers are the columns.
class ThrowRegionChart extends StatelessWidget {
  const ThrowRegionChart({super.key, required this.region, this.height = 232});
  final ThrowRegion region;
  final double height;

  @override
  Widget build(BuildContext context) {
    final ink = QuantlayReadingColors.of(context);
    final scheme = context.qlScheme;
    final r = region;
    final u = r.usual.center, t = r.tonight?.center;
    return Semantics(
      label:
          'Throw region: his usual centre ${_sec(u.dx)} seconds and '
          '${_one(u.dy)} air yards'
          '${t == null ? '' : '; tonight against ${r.coach}, ${_sec(t.dx)} seconds and ${_one(t.dy)} air yards'}.',
      excludeSemantics: true,
      child: SizedBox(
        height: height,
        child: CustomPaint(
          size: Size.infinite,
          painter: _RegionPainter(
            region: r,
            usualInk: ink.dotRest,
            tonightInk: ink.over,
            tonightWash: ink.overWash,
            dotInk: scheme.onSurface.withValues(alpha: .5),
            lineInk: ink.line,
            grid: scheme.outlineVariant.withValues(alpha: .6),
            band: scheme.surfaceContainerHigh.withValues(alpha: .5),
            label: context.qlType.metadata.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _RegionPainter extends CustomPainter {
  _RegionPainter({
    required this.region,
    required this.usualInk,
    required this.tonightInk,
    required this.tonightWash,
    required this.dotInk,
    required this.lineInk,
    required this.grid,
    required this.band,
    required this.label,
  });
  final ThrowRegion region;
  final Color usualInk, tonightInk, tonightWash, dotInk, lineInk, grid, band;
  final TextStyle label;

  /// The plot: room for the yards on the left, the layers on top and the
  /// seconds below.
  static Rect plot(Size size) =>
      Rect.fromLTRB(26, 16, size.width - 6, size.height - 18);

  void _text(Canvas canvas, String text, Offset at, double align) {
    final tp = TextPainter(
      text: TextSpan(text: text, style: label),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(at.dx - tp.width * align, at.dy - tp.height / 2));
    tp.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final box = plot(size);
    final (s0, s1) = region.seconds;
    // Air yards shown from 5 behind the line to 35 downfield.
    final a0 = math.max(region.air.$1, -5.0),
        a1 = math.min(region.air.$2, 35.0);
    double x(double s) => box.left + (s - s0) / (s1 - s0) * box.width;
    double y(double a) => box.bottom - (a - a0) / (a1 - a0) * box.height;
    Offset at(Offset p) => Offset(x(p.dx), y(p.dy));
    final edges = [s0, ...region.edges, s1];
    const names = ['<2', '2–2.5', '2.5–3', '3–4', '4+'];
    // The layers as alternating columns, named on top.
    for (var i = 0; i + 1 < edges.length; i++) {
      final l = x(edges[i]), r = x(edges[i + 1]);
      if (i.isOdd) {
        canvas.drawRect(
          Rect.fromLTRB(l, box.top, r, box.bottom),
          Paint()..color = band,
        );
      }
      if (i < names.length) {
        _text(canvas, names[i], Offset((l + r) / 2, box.top - 8), .5);
      }
    }
    final quiet = Paint()
      ..color = grid
      ..strokeWidth = 1;
    for (final a in [0.0, 10.0, 20.0, 30.0]) {
      if (a < a0 || a > a1) continue;
      canvas.drawLine(
        Offset(box.left, y(a)),
        Offset(box.right, y(a)),
        a == 0
            ? (Paint()
                ..color = lineInk.withValues(alpha: .6)
                ..strokeWidth = 1.2)
            : quiet,
      );
      _text(
        canvas,
        a == 0 ? 'LOS' : '${a.round()}',
        Offset(box.left - 4, y(a)),
        1,
      );
    }
    for (var s = s0.ceil().toDouble(); s <= s1; s += 1) {
      _text(
        canvas,
        s == s1.floorToDouble() ? '${s.round()} s' : '${s.round()}',
        Offset(x(s), box.bottom + 9),
        .5,
      );
    }
    canvas.save();
    canvas.clipRect(box);
    Path path(List<Offset> pts, {bool close = false}) {
      final p = Path()..moveTo(at(pts.first).dx, at(pts.first).dy);
      for (final q in pts.skip(1)) {
        final o = at(q);
        p.lineTo(o.dx, o.dy);
      }
      if (close) p.close();
      return p;
    }

    Paint stroke(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeJoin = StrokeJoin.round
      ..color = c;
    // Tonight's region under his usual's lines.
    if (region.tonight case final t?) {
      for (final l in t.inner) {
        if (l.length > 2) {
          canvas.drawPath(path(l, close: true), Paint()..color = tonightWash);
          canvas.drawPath(path(l, close: true), stroke(tonightInk, 2));
        }
      }
      for (final l in t.outer) {
        if (l.length > 2) {
          canvas.drawPath(
            path(l),
            stroke(tonightInk.withValues(alpha: .45), 1),
          );
        }
      }
    }
    for (final l in region.usual.inner) {
      if (l.length > 2) {
        canvas.drawPath(path(l, close: true), stroke(usualInk, 1.5));
      }
    }
    for (final l in region.usual.outer) {
      if (l.length > 2) {
        canvas.drawPath(path(l), stroke(usualInk.withValues(alpha: .5), 1));
      }
    }
    for (final p in region.meetings) {
      canvas.drawCircle(at(p), 2.2, Paint()..color = dotInk);
    }
    canvas.drawCircle(at(region.usual.center), 4.5, stroke(usualInk, 1.5));
    if (region.tonight case final t?) {
      canvas.drawCircle(at(t.center), 4.5, Paint()..color = tonightInk);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RegionPainter old) =>
      !identical(old.region, region) ||
      old.usualInk != usualInk ||
      old.tonightInk != tonightInk ||
      old.tonightWash != tonightWash ||
      old.dotInk != dotInk ||
      old.lineInk != lineInk ||
      old.grid != grid ||
      old.band != band ||
      old.label != label;
}

class _RegionLegend extends StatelessWidget {
  const _RegionLegend({required this.region});
  final ThrowRegion region;
  @override
  Widget build(BuildContext context) {
    final ink = QuantlayReadingColors.of(context), type = context.qlType;
    final scheme = context.qlScheme;
    Widget item(Widget swatch, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        swatch,
        const SizedBox(width: 6),
        Text(text, style: type.caption),
      ],
    );
    Widget box({Color? fill, required Color line}) => Container(
      width: 14,
      height: 10,
      decoration: BoxDecoration(
        color: fill,
        border: Border.all(color: line, width: 1.5),
        borderRadius: BorderRadius.circular(3),
      ),
    );
    final r = region;
    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: [
        item(box(line: ink.dotRest), 'His usual'),
        if (r.tonight != null)
          item(
            box(fill: ink.overWash, line: ink.over),
            'Tonight against ${r.coach}',
          ),
        if (r.meetings.isNotEmpty)
          item(
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.onSurface.withValues(alpha: .5),
              ),
            ),
            'His throws against him',
          ),
        Text(
          'Seconds from snap to throw across; yards the ball travels up. '
          'Each outline holds half of the throws, the faint line four fifths.',
          style: type.caption,
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- the layers
const _depthNames = ['Behind', '1–9', '10–19', '20+'];
const _groupNames = ['WR', 'TE', 'RB'];

List<Color> _depthInks(QuantlayReadingColors ink) => [
  for (final a in [.2, .4, .65, .95]) ink.over.withValues(alpha: a),
];
List<Color> _groupInks(QuantlayReadingColors ink) => [
  for (final a in [.95, .6, .3]) ink.dotRest.withValues(alpha: a),
];

class _StackLegend extends StatelessWidget {
  const _StackLegend();
  @override
  Widget build(BuildContext context) {
    final ink = QuantlayReadingColors.of(context), type = context.qlType;
    Widget key(String title, List<String> names, List<Color> inks) => Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(title, style: type.caption),
        for (final (i, n) in names.indexed)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: inks[i],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 4),
              Text(n, style: type.caption),
            ],
          ),
      ],
    );
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.start,
      gap: QSpace.hair,
      children: [
        Text('By time to throw', style: type.kicker),
        key('How far, in yards:', _depthNames, _depthInks(ink)),
        key('To:', _groupNames, _groupInks(ink)),
      ],
    );
  }
}

/// A clock layer: its yards a throw; its share of his throws on a track
/// with the league's tick and tonight's mark; completion, rating,
/// interception likelihood and yards a game; then where the throws went
/// (depth) and to whom (position), each as one stacked bar.
class _LayerRow extends StatelessWidget {
  const _LayerRow({required this.layer, required this.most, this.tonight});
  final ClockLayer layer;
  final int most;
  final int? tonight;

  @override
  Widget build(BuildContext context) {
    final l = layer, type = context.qlType;
    final ink = QuantlayReadingColors.of(context);
    final stats = [
      if (l.completion case final c?) '$c of 100 complete',
      if (l.rating case final r?) '${_one(r)} rating',
      if (l.intLikely case final i?) '${_one(i)} interceptions in 100',
      if (l.yardsPerGame case final y?) '${y.round()} yards a game',
    ];
    return Semantics(
      container: true,
      label:
          '${l.layer}: ${l.per100} of 100 throws'
          '${l.base == null ? '' : ', league ${l.base}'}'
          '${tonight == null ? '' : ', tonight ${tonight!}'}'
          '${l.perAttempt == null ? '' : ', ${_one(l.perAttempt!)} yards a throw'}'
          '${stats.isEmpty ? '' : ', ${stats.join(', ')}'}',
      excludeSemantics: true,
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.hair,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: Text(l.layer, style: type.label)),
              Text(
                l.perAttempt == null ? '—' : _one(l.perAttempt!),
                style: type.dataStrong,
              ),
              Text(' yards a throw', style: type.caption),
            ],
          ),
          SizedBox(
            height: 12,
            child: CustomPaint(
              size: Size.infinite,
              painter: _ShareTrackPainter(
                share: l.per100 / math.max(most, 1),
                base: l.base == null ? null : l.base! / math.max(most, 1),
                tonight: tonight == null ? null : tonight! / math.max(most, 1),
                fill: ink.dotRest,
                track: context.qlScheme.surfaceContainerHigh,
                tick: ink.line,
                mark: ink.over,
              ),
            ),
          ),
          Text(
            [
              '${l.per100} of 100 throws',
              if (tonight != null) 'tonight ${tonight!}',
              if (l.base != null) 'league ${l.base}',
            ].join(' · '),
            style: type.caption,
          ),
          if (stats.isNotEmpty) Text(stats.join(' · '), style: type.caption),
          if (l.depth != null || l.receivers != null)
            Row(
              children: [
                if (l.depth case final d?)
                  Expanded(
                    flex: 4,
                    child: _Stack(
                      values: d,
                      inks: _depthInks(ink),
                      names: _depthNames,
                    ),
                  ),
                if (l.depth != null && l.receivers != null)
                  const SizedBox(width: 8),
                if (l.receivers case final g?)
                  Expanded(
                    flex: 3,
                    child: _Stack(
                      values: g,
                      inks: _groupInks(ink),
                      names: _groupNames,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// A share on a track, the league's tick across it and tonight's mark
/// above it.
class _ShareTrackPainter extends CustomPainter {
  _ShareTrackPainter({
    required this.share,
    required this.fill,
    required this.track,
    required this.tick,
    required this.mark,
    this.base,
    this.tonight,
  });
  final double share;
  final double? base, tonight;
  final Color fill, track, tick, mark;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2 + 2, h = 6.0;
    final bar = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, cy - h / 2, size.width, h),
      const Radius.circular(3),
    );
    canvas.drawRRect(bar, Paint()..color = track);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, cy - h / 2, size.width * share.clamp(0, 1), h),
        const Radius.circular(3),
      ),
      Paint()..color = fill,
    );
    if (base case final b?) {
      final bx = size.width * b.clamp(0, 1);
      canvas.drawLine(
        Offset(bx, cy - h),
        Offset(bx, cy + h),
        Paint()
          ..color = tick
          ..strokeWidth = 1.5,
      );
    }
    if (tonight case final t?) {
      final tx = size.width * t.clamp(0, 1);
      final tri = Path()
        ..moveTo(tx - 4, 0)
        ..lineTo(tx + 4, 0)
        ..lineTo(tx, cy - h / 2)
        ..close();
      canvas.drawPath(tri, Paint()..color = mark);
    }
  }

  @override
  bool shouldRepaint(_ShareTrackPainter old) =>
      old.share != share ||
      old.base != base ||
      old.tonight != tonight ||
      old.fill != fill ||
      old.track != track ||
      old.tick != tick ||
      old.mark != mark;
}

/// Shares in 100 as one bar, each segment named inside when it fits.
class _Stack extends StatelessWidget {
  const _Stack({required this.values, required this.inks, required this.names});
  final List<int> values;
  final List<Color> inks;
  final List<String> names;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 18,
    child: CustomPaint(
      size: Size.infinite,
      painter: _StackPainter(
        values: values,
        inks: inks,
        names: names,
        light: context.qlType.metadata.copyWith(
          color: context.qlScheme.surface,
        ),
        dark: context.qlType.metadata.copyWith(
          color: context.qlScheme.onSurface,
        ),
      ),
    ),
  );
}

class _StackPainter extends CustomPainter {
  _StackPainter({
    required this.values,
    required this.inks,
    required this.names,
    required this.light,
    required this.dark,
  });
  final List<int> values;
  final List<Color> inks;
  final List<String> names;
  final TextStyle light, dark;

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<int>(0, (a, v) => a + v);
    if (total <= 0) return;
    var left = 0.0;
    for (final (i, v) in values.indexed) {
      final w = size.width * v / total;
      if (w <= 0) continue;
      final rect = Rect.fromLTWH(left, 0, math.max(w - 1, 0), size.height);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(3)),
        Paint()..color = inks[i % inks.length],
      );
      final tp = TextPainter(
        text: TextSpan(
          text: '$v',
          style: inks[i % inks.length].a >= .6 ? light : dark,
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      if (tp.width + 4 <= rect.width) {
        tp.paint(canvas, rect.center - Offset(tp.width / 2, tp.height / 2));
      }
      tp.dispose();
      left += w;
    }
  }

  @override
  bool shouldRepaint(_StackPainter old) =>
      !identical(old.values, values) ||
      !identical(old.inks, inks) ||
      old.light != light ||
      old.dark != dark;
}

// ---------------------------------------------------------------- receivers
/// Tonight's receivers down, the clock's layers across: of each receiver's
/// targets, how many came in each layer (the cell's wash deepens with it),
/// with his yards a target there below.
class _ReceiverTable extends StatelessWidget {
  const _ReceiverTable({required this.receivers});
  final List<ReceiverClock> receivers;
  @override
  Widget build(BuildContext context) {
    final type = context.qlType, ink = QuantlayReadingColors.of(context);
    const heads = ['<2', '2–2.5', '2.5–3', '3–4', '4+'];
    Widget cell(ReceiverClock r, int i) {
      final v = i < r.per100.length ? r.per100[i] : 0;
      final most = r.per100.fold<int>(1, math.max);
      final y = i < r.perTarget.length ? r.perTarget[i] : null;
      return Padding(
        padding: const EdgeInsets.all(1.5),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: ink.over.withValues(alpha: .08 + .5 * v / most),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              children: [
                Text('$v', style: type.dataStrong),
                Text(y == null ? '—' : _one(y), style: type.metadata),
              ],
            ),
          ),
        ),
      );
    }

    return Semantics(
      label: [
        for (final r in receivers)
          '${r.name}: ${[for (final (i, v) in r.per100.indexed) '${heads[i]} seconds $v'].join(', ')} of 100 targets',
      ].join('. '),
      excludeSemantics: true,
      child: Table(
        columnWidths: const {0: FlexColumnWidth(2.4)},
        defaultColumnWidth: const FlexColumnWidth(),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            children: [
              Text('In 100 targets · yards a target', style: type.metadata),
              for (final h in heads) Center(child: Text(h, style: type.kicker)),
            ],
          ),
          for (final r in receivers)
            TableRow(
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.name,
                        style: type.label,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${r.position} · ${r.targets} targets'
                        '${r.withHim > 0 ? ', ${r.withHim} from him' : ''}',
                        style: type.caption,
                      ),
                    ],
                  ),
                ),
                for (var i = 0; i < heads.length; i++) cell(r, i),
              ],
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- a coach
class _CoachBlock extends StatelessWidget {
  const _CoachBlock({required this.coach});
  final CoachClock coach;
  @override
  Widget build(BuildContext context) {
    final c = coach, type = context.qlType, m = c.meetings;
    final side = c.role == 'hc' ? 'teams' : 'defenses';
    final lines = <String>[];
    if (m.games == 0) {
      lines.add('He has not faced ${c.name}’s $side.');
    } else {
      final games = [
        for (final g in m.list.take(4)) '${g.season} week ${g.week} ${g.team}',
        if (m.list.length > 4) '${m.list.length - 4} more',
      ].join(', ');
      final b = m.box;
      lines.add(
        'His ${m.games == 1 ? 'game' : '${m.games} games'} against him ($games)'
        '${b == null ? '.' : ': ${b.throws} throws'
                  '${b.completion == null ? '' : ', ${b.completion} of 100 complete'}'
                  '${b.rating == null ? '' : ', ${_one(b.rating!)} rating'}'
                  ', ${b.interceptions} ${b.interceptions == 1 ? 'interception' : 'interceptions'}'
                  ', ${b.sacks} ${b.sacks == 1 ? 'sack' : 'sacks'}.'}',
      );
      if (m.clock case final k?) {
        if (k.later case final l?) {
          lines.add(
            'He threw ${_later(l)} in those games'
            '${k.laterAsOften == null ? '' : '; random sets of ${k.games} of his other games are this far off ${k.laterAsOften} in 100 times'}.',
          );
        }
        lines.add(
          'Their throw region overlaps his usual ${k.overlap} in 100'
          '${k.overlapAsOften == null ? '' : '; random sets of his games overlap this little or less ${k.overlapAsOften} in 100 times'}.',
        );
        lines.add(
          'By the clock: ${[for (final l in k.layers) '${l.short} ${l.per100}${l.base == null ? '' : ' (usual ${l.base})'}'].join(' · ')}.',
        );
      } else if (m.games > 0) {
        lines.add(
          'Those games have no clock yet (it is charted a season late).',
        );
      }
    }
    if (c.everyone case final e?) {
      final sec = e.seconds, comp = e.completion;
      lines.add(
        'Every passer against his $side, ${e.since}–${e.until} '
        '(${e.games} games, ${e.passers} passers)'
        '${sec == null ? '' : ': ${_later(sec).replaceFirst('his usual', 'their usual')}'
                  '${e.secondsLow == null ? '' : ' (${_sec(e.secondsLow!)} to ${_sec(e.secondsHigh!)})'}'}.'
        '${comp == null ? '' : ' At the same clock, ${_signed(comp)} completions in 100 against their usual'
                  '${e.completionLow == null ? '' : ' (${_signed(e.completionLow!)} to ${_signed(e.completionHigh!)})'}'}'
        '${e.interceptions == null ? '' : '; ${_one(e.interceptions!)} interceptions in 100 against ${_one(e.interceptionsExpected ?? 0)} expected'}.',
      );
    } else {
      lines.add(
        'Too few clocked throws against his $side to read what he does to passers.',
      );
    }
    return QColumn(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      gap: QSpace.snug,
      children: [for (final l in lines) Text(l, style: type.body)],
    );
  }
}
