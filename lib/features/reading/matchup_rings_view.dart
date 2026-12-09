import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../layout/spacing.dart';
import '../../theme.dart';
import '../../widgets/reveal_expansion.dart';
import '../../widgets/tactile_finish.dart';
import '../../widgets/team_identity_mark.dart';
import 'game_reading.dart';
import 'reading_marks.dart';
import 'reading_sections.dart';

/// Points against an average matchup, one decimal, always signed: "+0.5",
/// "−0.2", "0.0".
String signedPoints(double v) {
  final tenths = (v * 10).round();
  if (tenths == 0) return '0.0';
  return '${tenths > 0 ? '+' : '−'}${(tenths.abs() / 10).toStringAsFixed(1)}';
}

/// A measure in its football unit: "63.1%", "9.0 yds", "2.84 s".
String measureFigure(double? v, MatchupUnit unit) => v == null
    ? '—'
    : switch (unit) {
        MatchupUnit.share => '${(v * 100).toStringAsFixed(1)}%',
        MatchupUnit.yards => '${v.toStringAsFixed(1)} yds',
        MatchupUnit.seconds => '${v.toStringAsFixed(2)} s',
        MatchupUnit.number => v.toStringAsFixed(2),
      };

/// Where each of a ring's three parts lies on the bar, in points from an
/// average matchup (0), as (from, to).
///
/// Parts that push the same way stack outward from 0 in one fixed order:
/// the offence's usual nearest 0, then what the defence allows, then what
/// the rings inside carry out. A part that pushes the other way starts
/// again from 0 on the other side. So every part keeps its own length and
/// its place in the order, nothing overlaps, and the net (the tick) sits
/// where the two sides cancel, inside the longer side.
typedef RingSpans = ({
  (double, double) offence,
  (double, double) defence,
  (double, double) carried,
});

RingSpans ringSpans(MatchupRing ring) {
  var up = 0.0, down = 0.0;
  (double, double) place(double v) {
    if (v >= 0) return (up, up += v);
    return (down, down += v);
  }

  return (
    offence: place(ring.offencePts),
    defence: place(ring.defencePts),
    carried: place(ring.carriedPts),
  );
}

/// The one scale every bar in the section shares: the widest reach of any
/// ring either way, rounded up to half a point, never under half a point.
double ringScale(MatchupRings rings) =>
    math.max(.5, (rings.reach / .5 - 1e-9).ceil() * .5);

const _labelWidth = 96.0;
const _gutter = 8.0;
const _figureWidth = 48.0;
const _chevronWidth = 20.0;
const _rowHeight = 44.0;

String _lowerFirst(String s) =>
    s.isEmpty ? s : s[0].toLowerCase() + s.substring(1);

/// Where the points come from (docs/handoffs/matchup-rings.md): one panel
/// that shows an offence against the other side's defence, a pill switching
/// between the two offences, ring by ring from the line out, every bar on one
/// scale, and what they add up to. The bars and a ring's football numbers say
/// it all, so no sentences repeat them (owner 2026-10-15: "these appear to be
/// saying the same thing … remove the text"). It explains the matchup; it
/// carries no score and is not a pick. A reading without the block shows the
/// waiting state; the section stays.
class MatchupRingsView extends StatelessWidget {
  const MatchupRingsView({super.key, required this.reading});
  final GameReading reading;

  static const fallbackNote = 'Explains the matchup; not a pick.';

  @override
  Widget build(BuildContext context) {
    final r = reading, rings = r.matchupRings, type = context.qlType;
    // The page reads the away side first everywhere; so do the panels.
    final directions = [
      for (final code in [r.away, r.home]) ?rings?.forOffence(code),
    ];
    if (rings == null || directions.isEmpty) {
      return QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.tight,
        children: [
          Text('Waiting', style: type.label),
          Text(
            'Where each offence’s points come from isn’t in this game’s reading yet.',
            style: type.body,
          ),
        ],
      );
    }
    final scale = ringScale(rings);
    return QTeamIdentityScope(
      teams: [r.away, r.home],
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.snug,
        children: [
          RepaintBoundary(
            child: MatchupRingsPanel(
              key: const ValueKey('matchup-rings'),
              reading: r,
              directions: directions,
              scale: scale,
            ),
          ),
          Text(rings.note ?? fallbackNote, style: type.caption),
        ],
      ),
    );
  }
}

/// Both offences in one panel: the pill picks which offence is shown
/// against the other side's defence, then a legend, the shared scale, the
/// four rings from the line out (a tap opens a ring's football numbers) and
/// what they add up to.
class MatchupRingsPanel extends StatefulWidget {
  const MatchupRingsPanel({
    super.key,
    required this.reading,
    required this.directions,
    required this.scale,
  });
  final GameReading reading;

  /// The offences in the page's order (the away side first); the pill
  /// opens on the first.
  final List<MatchupDirection> directions;

  /// Points from 0 to either end of every bar.
  final double scale;

  @override
  State<MatchupRingsPanel> createState() => _MatchupRingsPanelState();
}

class _MatchupRingsPanelState extends State<MatchupRingsPanel> {
  String? shownOffence;

  /// Opened rings, by offence: each side keeps its own across the pill.
  final open = <(String, MatchupRingKind)>{};

  @override
  Widget build(BuildContext context) {
    final r = widget.reading, type = context.qlType;
    final d = widget.directions.firstWhere(
      (d) => d.offence == shownOffence,
      orElse: () => widget.directions.first,
    );
    final offence = teamName(r, d.offence);
    final defence = teamName(r, d.defence);
    return ReadingCard(
      role: QSurfaceRole.sheet,
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.tight,
        children: [
          // The selector token's pill, one segment per offence, centred
          // (owner 2026-10-15: "center").
          Align(
            alignment: Alignment.center,
            child: TactileSegmentedButton<String>(
              key: const ValueKey('matchup-rings-switch'),
              segments: [
                for (final x in widget.directions)
                  ButtonSegment(
                    value: x.offence,
                    label: Text('${teamName(r, x.offence)} offence'),
                  ),
              ],
              selected: {d.offence},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => shownOffence = v.first),
            ),
          ),
          _Legend(direction: d, offence: offence, defence: defence),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The scale heads the rows, so an opened ring never parts
              // it from the bars.
              _Axis(scale: widget.scale),
              for (final ring in d.rings)
                _RingRow(
                  key: ValueKey('ring-${d.offence}-${ring.kind.name}'),
                  ring: ring,
                  direction: d,
                  offence: offence,
                  defence: defence,
                  scale: widget.scale,
                  open: open.contains((d.offence, ring.kind)),
                  onTap: () => setState(() {
                    final key = (d.offence, ring.kind);
                    if (!open.remove(key)) open.add(key);
                  }),
                ),
            ],
          ),
          QMeasure(
            child: QColumn(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              gap: QSpace.tight,
              children: [
                // The one line the bars don't say at a glance: their sum.
                // The section's own note says against what.
                Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Adds up to '),
                      TextSpan(
                        text: signedPoints(d.totalPts),
                        style: type.bodyEmphasis,
                      ),
                      TextSpan(text: ' for $offence.'),
                    ],
                  ),
                  style: type.read,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Which colour is which: the offence's usual and what the defence allows
/// in the teams' own colours, what the inner rings carry out hatched in the
/// neutral ink. The words always travel with the colour.
class _Legend extends StatelessWidget {
  const _Legend({
    required this.direction,
    required this.offence,
    required this.defence,
  });
  final MatchupDirection direction;
  final String offence, defence;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType;
    final inks = _BarInks.of(context, direction);
    Widget key(Color? solid, String words) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ExcludeSemantics(
          child: SizedBox.square(
            dimension: 12,
            child: CustomPaint(
              painter: _SwatchPainter(
                solid: solid,
                hatch: inks.carried,
                wash: inks.carriedWash,
              ),
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(words, style: type.caption),
      ],
    );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 12,
      runSpacing: 4,
      children: [
        key(inks.offence, '$offence usual'),
        key(inks.defence, '$defence allow'),
        key(null, 'Carried from inside'),
      ],
    );
  }
}

/// The inks of one panel's bars, resolved on the card they sit on: each
/// team's identity colour (adapted to clear the card for contrast, kept
/// apart from the other team's), the neutral hatch and the rules.
class _BarInks {
  const _BarInks({
    required this.offence,
    required this.defence,
    required this.carried,
    required this.carriedWash,
    required this.zero,
    required this.tick,
    required this.ground,
  });
  final Color offence, defence, carried, carriedWash, zero, tick, ground;

  static _BarInks of(BuildContext context, MatchupDirection d) {
    final scheme = context.qlScheme, ink = QuantlayReadingColors.of(context);
    // The offence's usual in its team's colour and what the defence allows
    // in the defence's (owner 2026-10-08, "the graphs that show the team vs
    // team things"); off a game's page, teal and mineral.
    final ground = QTeamIdentityScope.ground(context);
    final bars = QuantlayBarTokens.of(context);
    return _BarInks(
      offence: clearOn(bars.teamBar(d.offence, bars.lead), ground),
      defence: clearOn(bars.teamBar(d.defence, bars.other), ground),
      carried: ink.close,
      carriedWash: scheme.surfaceContainerHighest,
      zero: scheme.outlineVariant,
      tick: ink.line,
      ground: ground,
    );
  }
}

/// One ring: its name, the bar, its net and the control that opens its
/// football numbers.
class _RingRow extends StatelessWidget {
  const _RingRow({
    super.key,
    required this.ring,
    required this.direction,
    required this.offence,
    required this.defence,
    required this.scale,
    required this.open,
    required this.onTap,
  });
  final MatchupRing ring;
  final MatchupDirection direction;
  final String offence, defence;
  final double scale;
  final bool open;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, scheme = context.qlScheme;
    final motion = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : QuantlayMotion.utilityDuration;
    final r = ring;
    final row = Semantics(
      button: true,
      expanded: open,
      label:
          '${r.label}: $offence usual ${signedPoints(r.offencePts)}, '
          '$defence allow ${signedPoints(r.defencePts)}, carried from inside '
          '${signedPoints(r.carriedPts)}; ${signedPoints(r.pts)} points '
          'against an average matchup',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(context.qlShapes.sm),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _rowHeight),
          child: Row(
            children: [
              SizedBox(
                width: _labelWidth,
                child: Text(r.label, style: type.label),
              ),
              const SizedBox(width: _gutter),
              Expanded(
                child: MatchupRingBar(
                  ring: r,
                  direction: direction,
                  scale: scale,
                ),
              ),
              const SizedBox(width: _gutter),
              ReadingFigure(
                signedPoints(r.pts),
                width: _figureWidth,
                style: type.dataStrong,
              ),
              SizedBox(
                width: _chevronWidth,
                child: AnimatedRotation(
                  turns: open ? .5 : 0,
                  duration: motion,
                  curve: QuantlayMotion.standardCurve,
                  child: Icon(
                    Icons.expand_more,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    // The numbers open beneath by growing the box (a clip, never a fade);
    // on a phone the opened ring is kept in view.
    return QRevealExpansion(
      expanded: open,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          row,
          AnimatedSize(
            duration: motion,
            curve: QuantlayMotion.standardCurve,
            alignment: Alignment.topCenter,
            child: open
                ? Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 8),
                    child: _RingMeasures(
                      ring: r,
                      offence: offence,
                      defence: defence,
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// A ring's bar on the section's shared scale: 0 (an average matchup) at
/// its middle, the parts stacked as [ringSpans] lays them, and a tick at
/// the net.
class MatchupRingBar extends StatelessWidget {
  const MatchupRingBar({
    super.key,
    required this.ring,
    required this.direction,
    required this.scale,
  });
  final MatchupRing ring;
  final MatchupDirection direction;

  /// Points from 0 to either end: the same for every bar in the section.
  final double scale;

  @override
  Widget build(BuildContext context) {
    final inks = _BarInks.of(context, direction);
    return SizedBox(
      height: _rowHeight,
      child: CustomPaint(
        painter: _RingBarPainter(
          spans: ringSpans(ring),
          net: ring.pts,
          scale: scale,
          offence: inks.offence,
          defence: inks.defence,
          carried: inks.carried,
          carriedWash: inks.carriedWash,
          zero: inks.zero,
          tick: inks.tick,
          ground: inks.ground,
        ),
      ),
    );
  }
}

/// Bar geometry shared by the bar and the legend's swatch.
abstract final class _Bar {
  /// The bar's thickness, the net tick's height, the surface gap between
  /// touching parts, the rounded data end and the room kept at each end.
  static const thickness = 12.0, tick = 18.0, gap = 2.0, end = 6.0, pad = 3.0;


  /// A carried part: a soft wash of the carried ink, no stripes (the
  /// board's softer bars).
  static void hatch(Canvas canvas, RRect shape, Paint wash, Paint stroke) {
    canvas.drawRRect(
      shape,
      Paint()..color = stroke.color.withValues(alpha: .38),
    );
  }
}

class _RingBarPainter extends CustomPainter {
  _RingBarPainter({
    required this.spans,
    required this.net,
    required this.scale,
    required this.offence,
    required this.defence,
    required this.carried,
    required this.carriedWash,
    required this.zero,
    required this.tick,
    required this.ground,
  }) : _fill = Paint(),
       _wash = Paint()..color = carriedWash,
       _hatch = Paint()
         ..color = carried
         ..strokeWidth = 1.2;
  final RingSpans spans;
  final double net, scale;
  final Color offence, defence, carried, carriedWash, zero, tick, ground;

  // Made with the painter, reused by every paint.
  final Paint _fill, _wash, _hatch;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2, x0 = size.width / 2;
    final unit = math.max(0.0, x0 - _Bar.pad) / scale;
    // An average matchup: a hairline through every row.
    _fill.color = zero;
    canvas.drawRect(Rect.fromLTWH(x0 - .5, 0, 1, size.height), _fill);
    // The ends of each side's stack: the part that reaches one of them is
    // the outermost, and only it wears the rounded data end.
    final (o, d, c) = (spans.offence, spans.defence, spans.carried);
    final top = math.max(math.max(o.$2, d.$2), math.max(c.$2, 0.0));
    final bottom = math.min(math.min(o.$2, d.$2), math.min(c.$2, 0.0));
    void part((double, double) span, Color? solid) {
      final (from, to) = span;
      if (from == to) return;
      final outward = to > from ? 1.0 : -1.0;
      final outer = to == (outward > 0 ? top : bottom);
      // The surface gap: half a gap off each touching end; the zero keeps
      // its own gap; the data end is exact.
      final a = x0 + from * unit + outward * _Bar.gap / 2;
      final b = x0 + to * unit - (outer ? 0 : outward * _Bar.gap / 2);
      if ((b - a) * outward < .5) return;
      final rect = Rect.fromLTRB(
        math.min(a, b),
        cy - _Bar.thickness / 2,
        math.max(a, b),
        cy + _Bar.thickness / 2,
      );
      final round = Radius.circular(
        outer ? math.min(_Bar.end, rect.width / 2) : 0,
      );
      final shape = RRect.fromRectAndCorners(
        rect,
        topLeft: outward < 0 ? round : Radius.zero,
        bottomLeft: outward < 0 ? round : Radius.zero,
        topRight: outward > 0 ? round : Radius.zero,
        bottomRight: outward > 0 ? round : Radius.zero,
      );
      if (solid == null) {
        _Bar.hatch(canvas, shape, _wash, _hatch);
      } else {
        _fill.color = solid;
        canvas.drawRRect(shape, _fill);
      }
    }

    part(o, offence);
    part(d, defence);
    part(c, null);
    // The net: a tick ringed in the card's own colour so it reads over any
    // part it crosses.
    final x = (x0 + net * unit).clamp(_Bar.pad, size.width - _Bar.pad);
    _fill.color = ground;
    canvas.drawRect(
      Rect.fromLTRB(
        x - 2,
        cy - _Bar.tick / 2 - 1,
        x + 2,
        cy + _Bar.tick / 2 + 1,
      ),
      _fill,
    );
    _fill.color = tick;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTRB(x - 1, cy - _Bar.tick / 2, x + 1, cy + _Bar.tick / 2),
        const Radius.circular(1),
      ),
      _fill,
    );
  }

  @override
  bool shouldRepaint(_RingBarPainter old) =>
      old.spans != spans ||
      old.net != net ||
      old.scale != scale ||
      old.offence != offence ||
      old.defence != defence ||
      old.carried != carried ||
      old.carriedWash != carriedWash ||
      old.zero != zero ||
      old.tick != tick ||
      old.ground != ground;
}

/// A legend key: a team's solid colour, or the carried part's hatch.
class _SwatchPainter extends CustomPainter {
  _SwatchPainter({required this.solid, required this.hatch, required this.wash})
    : _fill = Paint()..color = solid ?? wash,
      _wash = Paint()..color = wash,
      _hatch = Paint()
        ..color = hatch
        ..strokeWidth = 1.2;
  final Color? solid;
  final Color hatch, wash;
  final Paint _fill, _wash, _hatch;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(3),
    );
    if (solid == null) {
      _Bar.hatch(canvas, shape, _wash, _hatch);
    } else {
      canvas.drawRRect(shape, _fill);
    }
  }

  @override
  bool shouldRepaint(_SwatchPainter old) =>
      old.solid != solid || old.hatch != hatch || old.wash != wash;
}

/// The shared scale above the rows: its two ends and 0, lined up with
/// the bars.
class _Axis extends StatelessWidget {
  const _Axis({required this.scale});
  final double scale;

  @override
  Widget build(BuildContext context) {
    final style = context.qlType.metadata.copyWith(
      color: context.qlScheme.onSurfaceVariant,
    );
    return ExcludeSemantics(
      child: Row(
        children: [
          const SizedBox(width: _labelWidth + _gutter),
          Expanded(
            child: SizedBox(
              height: 18,
              child: Stack(
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(signedPoints(-scale), style: style),
                  ),
                  Align(child: Text('0', style: style)),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(signedPoints(scale), style: style),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: _gutter + _figureWidth + _chevronWidth),
        ],
      ),
    );
  }
}

/// A ring's football numbers: what meets there, then each measure as the
/// offence's usual, what the defence allows, this game and the league.
class _RingMeasures extends StatelessWidget {
  const _RingMeasures({
    required this.ring,
    required this.offence,
    required this.defence,
  });
  final MatchupRing ring;
  final String offence, defence;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, r = ring;
    final units = r.offenceUnit != null && r.defenceUnit != null
        ? '${r.offenceUnit} against ${_lowerFirst(r.defenceUnit!)}.'
        : null;
    Widget columns(List<Widget> cells) => Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [for (final c in cells) Expanded(child: c)],
    );
    return ReadingCard(
      role: QSurfaceRole.sheet,
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.tight,
        children: [
          if (units != null) Text(units, style: type.caption),
          if (r.measures.isEmpty)
            Text(
              'The football numbers behind this part aren’t in the reading yet.',
              style: type.body,
            )
          else ...[
            ExcludeSemantics(
              child: columns([
                for (final h in ['Usual', 'Allows', 'This game', 'League'])
                  Text(h, textAlign: TextAlign.end, style: type.kicker),
              ]),
            ),
            for (final m in r.measures)
              _MeasureRow(measure: m, offence: offence, defence: defence),
            Text(
              'Usual is the $offence offence; allows is the $defence defence.',
              style: type.caption,
            ),
          ],
          if (r.untracked >= .005)
            Text(
              '${(r.untracked * 100).round()}% of this part is read from new '
              'players’ profiles (rookies, new signings).',
              style: type.caption,
            ),
        ],
      ),
    );
  }
}

class _MeasureRow extends StatelessWidget {
  const _MeasureRow({
    required this.measure,
    required this.offence,
    required this.defence,
  });
  final MatchupMeasure measure;
  final String offence, defence;

  @override
  Widget build(BuildContext context) {
    final type = context.qlType, m = measure;
    String f(double? v) => measureFigure(v, m.unit);
    return Semantics(
      container: true,
      label:
          '${m.label}: $offence usual ${f(m.offence)}, $defence allow '
          '${f(m.defence)}, this game ${f(m.matchup)}, league ${f(m.league)}',
      excludeSemantics: true,
      child: QColumn(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        gap: QSpace.hair,
        children: [
          Text(m.label, style: type.label),
          Row(
            children: [
              for (final (v, strong) in [
                (m.offence, false),
                (m.defence, false),
                (m.matchup, true),
                (m.league, false),
              ])
                Expanded(
                  child: ReadingFigure(
                    f(v),
                    style: strong ? type.dataStrong : type.data,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
